# terraform-azure-keyvault

Deploys one Azure Key Vault per application per environment. The module is
**control plane only**: it creates the vault, its private endpoint, and (when
`monitoring` is set) its diagnostic setting and alerts, and stamps tracking tags. It does **not** create keys, a managed identity, or any role
assignment. Those live elsewhere:

- **Keys** are created by the separate `terraform-azure-keyvault-key` module.
- **Access** (the deploying SP's `[ENV] Key Vault Operator`, and app-identity
  secret/crypto access) is granted once per vault by the **central assignment
  layer**.

## Tier

**Gold.** Key Vault maps onto the standard interfaces differently from a data
service, and the module is honest about that rather than adding no-op knobs:

| Interface | Implemented? | Why |
|---|---|---|
| `networking` (Bronze) | yes | one private endpoint on the `vault` sub-resource |
| `encryption` (Bronze) | no | Key Vault *is* the key store |
| `high_availability` (Silver) | built in | Key Vault replicates within the region on its own; there is nothing to switch on |
| monitoring (Silver) | yes, optional | diagnostic setting + availability, latency and saturation alerts |
| `backup` (Gold) | no | Azure Backup does not support Key Vault. Data is protected by soft delete and purge protection (enforced), a deletion alert, and a tested recovery runbook — see [Data protection and recovery](#data-protection-and-recovery) |
| `multi_region` (Platinum) | built in | Microsoft replicates the vault to the paired region and fails over on its own |

Plus the supporting `lock` interface.

`monitoring` is **optional** (default `null`) so that Bronze callers can move to
this version without changing their code. Production (Gold) deployments should
set it: without it there are no logs and no alerts, and a deleted key can go
unnoticed until its soft-delete window ends.

## What it enforces

| Setting | Value | Why |
|---|---|---|
| `rbac_authorization_enabled` | `true` | Access via RBAC custom roles, granted centrally |
| `purge_protection_enabled` | `true` | Prevents permanent data loss |
| `soft_delete_retention_days` | 7–90 (default 90) | Soft delete cannot be disabled |
| `public_network_access_enabled` | `false` | Private networking only |
| `network_acls.default_action` | `Deny` | Deny by default, bypass Azure services |
| Private DNS zone group | none | DNS is wired externally |

## Usage

```hcl
module "keyvault" {
  source = "git::https://<host>/terraform-azure-keyvault.git?ref=v0.2.0"

  application_code           = "myapp"
  environment                = "prd"
  location                   = "westeurope"
  target_resource_group_name = "rg-myapp-prd-001"

  company = "contoso"
  owner   = "platform-team"

  sku_name = "premium"

  networking = {
    subnet_id = azurerm_subnet.privatelink.id
    # Optional: pin a static IP. Leave out for a dynamic IP on the "vault"
    # sub-resource.
    # private_endpoints = { vault = { private_ip_address = "10.0.1.10" } }
  }

  monitoring = {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
    action_group_id            = azurerm_monitor_action_group.platform.id
    # alerts = { saturation = { threshold = 60 } }   # optional overrides
  }

  lock = {
    enabled = true
    level   = "CanNotDelete"
  }

  # source_repo is set by the pipeline via TF_VAR_source_repo.
}
```

More examples: [`examples/basic`](examples/basic) (no monitoring) and
[`examples/gold`](examples/gold).

Register DNS from the output:

```hcl
# Feed module.keyvault.private_endpoint_dns into your Private DNS registration.
output "kv_dns" {
  value = module.keyvault.private_endpoint_dns
}
```

## Monitoring

Set `monitoring` and the module creates one diagnostic setting on the vault that
sends to `monitoring.log_analytics_workspace_id`:

| Collected | Notes |
|---|---|
| `AuditEvent` logs | always on — the deletion alert queries them |
| `AzurePolicyEvaluationDetails` logs | only if listed in `monitoring.log_categories` (export is billed) |
| `AllMetrics` | always on |

Logs land in the `AzureDiagnostics` table.

Alerts, all notifying `monitoring.action_group_id`:

| Alert | Condition | Default threshold | Default severity |
|---|---|---|---|
| Availability | `Availability` average below threshold over 15m | 99 % | 1 |
| Latency | `ServiceApiLatency` average above threshold over 15m | 1000 ms | 2 |
| Saturation | `SaturationShoebox` average above threshold over 15m | 75 % | 2 |
| Deletion | any vault, key, secret or certificate delete or purge in the last 15m | — | 1 |

Each alert can be turned off or retuned under `monitoring.alerts`. Set
`monitoring.alerts.enabled = false` to keep diagnostics without any alert; the
action group is then not required.

**Saturation** is the share of the vault's request quota in use. Near 100 % the
vault throttles (HTTP 429), and every service that unwraps a CMK from this vault
starts failing. That is why it is a baseline alert for a CMK vault.

The deletion alert is a log query, and `AzureDiagnostics` does not exist in a new
workspace until the first log arrives. The module sets `skip_query_validation`
so the first apply does not fail on that.

## Data protection and recovery

The Gold standard asks for backup. For Key Vault that is met by the service's own
recovery features rather than a Backup Vault, because **Azure Backup does not
support Key Vault**.

| Gold requirement | How this module meets it |
|---|---|
| Backup on by default | soft delete and purge protection are always on and cannot be turned off |
| Retention with an enforced minimum | `soft_delete_retention_days`, 7–90, default 90 (set once, at creation) |
| Backup data isolated from the resource | Microsoft replicates the vault inside the region and to the paired region |
| Soft delete must not be disabled | enforced |
| Backup health alerts | replaced by the **deletion alert** — there is no backup job to fail |
| Recovery documented and tested | the runbook below; run it in a non-production vault before the module is published |

Purge protection means that **nobody**, including an administrator, can
permanently delete the vault or an object in it before the retention period ends.

### Recover a deleted key, secret or certificate

Within `soft_delete_retention_days` of the delete:

```bash
# List what is recoverable
az keyvault key list-deleted         --vault-name <vault>
az keyvault secret list-deleted      --vault-name <vault>
az keyvault certificate list-deleted --vault-name <vault>

# Recover it (all versions come back)
az keyvault key recover         --vault-name <vault> --name <key>
az keyvault secret recover      --vault-name <vault> --name <secret>
az keyvault certificate recover --vault-name <vault> --name <cert>
```

The caller needs the matching data-plane permission on the vault (for keys,
`[ENV] Key Vault Operator` must include `keys/recover/action`).

### Recover a deleted vault

```bash
az keyvault list-deleted
az keyvault recover --name <vault> --location <region>
```

Recovering the vault brings back all its objects. Recovering it **outside
Terraform** is expected — afterwards, run a plan and check that it shows no
changes. The private endpoint is not part of the vault: if it was deleted too,
the next apply recreates it.

### Manual backup of a single object (optional)

Use this before risky changes to a CMK, or when the business needs an offline
copy:

```bash
az keyvault key backup  --vault-name <vault> --name <key> --file <key>.blob
az keyvault key restore --vault-name <vault> --file <key>.blob
```

A backup can only be restored to a vault in the **same subscription and
geography**, and it does not update when the key rotates. Microsoft advises using
backups only with a business reason; soft delete covers most cases.

### Test the recovery (required before publishing)

In a non-production vault deployed with this module and `monitoring` set:

1. Create a test secret, then delete it.
2. Check that the deletion alert fires and the action group is notified (allow up
   to 15 minutes plus log ingestion delay).
3. Recover the secret with the commands above and read it back.
4. Record the date and the result under `[Unreleased]` in [CHANGELOG.md](CHANGELOG.md),
   so it ships in the release notes of the next version.

## Upgrade guide — 0.1.0 (Bronze) → 0.2.0 (Gold)

**What changed**

| Change | Type |
|---|---|
| New `monitoring` input | optional, default `null` |
| New resources (only when `monitoring` is set): 1 diagnostic setting, 3 metric alerts, 1 log alert | added |
| New output `diagnostic_setting_id` | added |
| `module_version` tag goes from `0.1.0` to `0.2.0` | in-place tag update |
| Existing variables and defaults | unchanged |

**Steps**

1. Change the module `ref` to `v0.2.0`.
2. Run a plan with no other change. Expect only the `module_version` tag update
   on the vault and the private endpoint — no replace, no destroy.
3. Add the `monitoring` block (workspace + action group) and plan again. Expect
   only new resources: `azurerm_monitor_diagnostic_setting.this[0]`, the metric
   alerts and the deletion alert.
4. Apply.

**State:** no `terraform state mv` and no import is needed.

**Downtime:** none. The vault is not changed; only tags and new monitoring
resources.

**If the vault already has a diagnostic setting** (for example from Azure
Policy), Azure allows at most five per resource and two settings cannot send the
same category to the same workspace. Remove the old one, or point this module at a
different workspace, before applying.

**Check it works after the upgrade**

- In the workspace, `AzureDiagnostics | where ResourceProvider == "MICROSOFT.KEYVAULT"`
  returns rows within about 15 minutes.
- The alert rules show as enabled in Azure Monitor.
- Run the recovery test above once.

## Inputs

| Name | Type | Default | Required |
|---|---|---|---|
| `application_code` | `string` | — | yes |
| `environment` | `string` (`dev`/`sim`/`uat`/`prd`) | — | yes |
| `location` | `string` | — | yes |
| `object_index` | `string` (3 digits, `000`=random) | `"000"` | no |
| `target_resource_group_name` | `string` | — | yes |
| `company` | `string` | — | yes |
| `owner` | `string` | — | yes |
| `tags` | `map(string)` | `{}` | no |
| `source_repo` | `string` | — | yes (pipeline) |
| `sku_name` | `string` (`standard`/`premium`) | `"standard"` | no |
| `soft_delete_retention_days` | `number` (7–90) | `90` | no |
| `networking` | `object` | — | yes |
| `lock` | `object` | `{ enabled = false }` | no |
| `monitoring` | `object` | `null` | no (recommended at Gold) |

## Outputs

| Name | Description |
|---|---|
| `id` | Key Vault resource ID |
| `name` | Composed vault name |
| `vault_uri` | Data-plane URI |
| `tenant_id` | Tenant ID |
| `private_endpoint_dns` | FQDN + IP pairs for external DNS registration |
| `diagnostic_setting_id` | Diagnostic setting ID, or `null` without monitoring |

## Testing

```bash
terraform test
```

The suite uses a mocked `azurerm` provider, so it needs no Azure credentials and
runs in CI. It covers every variable validation and a full plan with and without
monitoring.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Notes

- **Naming:** the module composes `kv-<application_code>-<environment>-<object_index>`
  and enforces the 24-character Key Vault limit (`application_code` ≤ 13 chars).
- **`soft_delete_retention_days` is write-once.** Azure lets this value be set only
  at creation and never updated. Pick it deliberately (default 90); changing it on
  an existing vault fails the apply.
- **Production keys should be HSM-backed.** Per the Microsoft security baseline
  (MCSB DP-8), production workloads should use a `premium` vault with `RSA-HSM`
  keys (FIPS 140-validated). Set `sku_name = "premium"` here and `key_type =
  "RSA-HSM"` in the keys module.
- **`.terraform.lock.hcl`** is written and committed by the release pipeline.
- **Before use:** the service assessment (usage guidelines + the per-environment
  `[ENV] Key Vault Operator` custom role) must be complete.
