# terraform-azure-storage

Deploys one Azure Storage account (GPv2, Standard) with private endpoints,
customer-managed key encryption, zone redundancy, diagnostics, alerts and
operational blob backup.

The module is control plane plus its own identity. It does **not** create
containers, file shares, or any access grant for an application team — those live
in the **central assignment layer**. The CMK itself comes from the separate
`terraform-azure-keyvault-key` module.

## Tier

**Gold.** It implements `networking` and `encryption` (Bronze), `high_availability`
plus monitoring (Silver), and `backup` (Gold). `multi_region` (Platinum) is not
implemented — for Storage that is `RA-GZRS`, and moving replication families
replaces the account, so it belongs to a deliberate Platinum upgrade rather than a
flag flipped by accident.

> **Read this before your first apply.** Azure forces a **new storage account**
> when `account_replication_type` moves between the LRS family and the ZRS family.
> `high_availability.enabled` is what picks that family. Setting it after the
> account exists destroys and recreates it — with the data. Decide zone redundancy
> up front.

## What it enforces

| Setting | Value | Why |
|---|---|---|
| `public_network_access_enabled` | `false` | private networking only |
| `network_rules.default_action` | `Deny` (bypass `AzureServices`) | deny by default |
| `min_tls_version` | `TLS1_2` | enforced encryption standard |
| `https_traffic_only_enabled` | `true` | no plaintext transport |
| `shared_access_key_enabled` | `false` | Entra ID auth only — see below |
| `allow_nested_items_to_be_public` | `false` | no anonymous blob access |
| `infrastructure_encryption_enabled` | `true` | second platform encryption layer, create-time only |
| `cross_tenant_replication_enabled` | `false` | no object replication out of the tenant |
| blob + container soft delete | always on | prevents accidental permanent loss |
| `account_kind` / `account_tier` | `StorageV2` / `Standard` | required for private endpoints and CMK |
| Private DNS zone group | none | DNS is wired externally |

**Shared keys are disabled.** Connection strings and account keys do not work, and
the module exposes no key outputs. Applications authenticate with a managed
identity, granted by the central layer. Terraform itself cannot create containers
or blobs in this account without `storage_use_azuread` in the provider block.

## Usage

```hcl
module "storage" {
  source = "git::https://<host>/terraform-azure-storage.git?ref=v0.1.0"

  application_code           = "myapp"
  environment                = "prd"
  location                   = "westeurope"
  target_resource_group_name = "rg-myapp-prd-001"

  company = "contoso"
  owner   = "platform-team"

  networking = {
    subnet_id = azurerm_subnet.privatelink.id
    # Default is blob + file. Name sub-resources explicitly to change that:
    # private_endpoints = { blob = {}, file = {}, dfs = {} }
  }

  encryption = {
    enabled         = true
    key_id          = module.cmk.key_id          # data-plane URI, used by the account
    key_resource_id = module.cmk.key_resource_id # ARM ID, used by the self-grant
  }

  high_availability = { enabled = true } # ZRS. Cannot be changed later.

  monitoring = {
    log_analytics_workspace_id = var.log_analytics_workspace_id
    action_group_id            = var.action_group_id
  }

  backup = {
    enabled        = true
    retention_days = 90
    geo_redundant  = true
  }

  # source_repo is set by the pipeline via TF_VAR_source_repo.
}
```

Register DNS from the output:

```hcl
output "storage_dns" {
  value = module.storage.private_endpoint_dns
}
```

See `examples/basic` and `examples/gold`.

## Naming

The module composes `st<application_code><environment><object_index>` — storage
account names allow no hyphens, so the standard hyphenated pattern is not
reproducible. The name is **not** truncated to fit: if it would exceed 24
characters the plan fails with the budget, because silently trimming would produce
a name you did not ask for and two application codes could collide.

`application_code` may be at most 16 characters, or 12 with `random_name_suffix`.

**`random_name_suffix`** adds 4 random characters for global uniqueness. Leave it
off: names then match the convention exactly. Turn it on only when creation fails
with `StorageAccountAlreadyTaken`, and only *before* the account exists — enabling
it later renames the account, which Azure implements as destroy and recreate.

## Networking

One private endpoint per requested sub-resource, none registered in a Private DNS
zone. Supported: `blob`, `file`, `queue`, `table`, `web`, `dfs` and their
`_secondary` variants. Default is `blob` + `file`.

Requesting `dfs` also requires `blob` — Azure redirects some Data Lake operations
to the blob endpoint, and the module rejects the pair at plan time.

## Encryption

| Field | Value |
|---|---|
| CMK API | native `customer_managed_key` block |
| Versionless `key_id` supported? | Yes |
| If versionless | auto-rotates — picks up new key versions on its own |
| If versioned | pinned — rotation needs an apply with a new `key_id` |
| Identity used | the module's own user-assigned identity (self-grant) |

Storage requires a **user-assigned** identity for CMK, so the module creates one,
grants it `[ENV] Key Vault Operator` **on the key**, and only then creates the
account. That ordering is enforced with `depends_on` on the role assignment: the
account references the identity but nothing ties it to the grant, and Terraform
would otherwise create the account first and fail the CMK check.

`encryption.key_resource_id` is required alongside `key_id` because a role
assignment scope is an ARM resource ID and cannot be derived from the data-plane
URI. Both come from the keys module.

## Monitoring

Diagnostics go to the workspace in `monitoring.log_analytics_workspace_id`:

| Target | What is collected |
|---|---|
| the account | metrics: `Transaction`, `Capacity` |
| `blobServices/default` | logs: `StorageRead`, `StorageWrite`, `StorageDelete`; metrics: `Transaction` |
| the Backup Vault (when the module creates it) | all log categories, so the backup alerts can query them |

Account-level logs do not exist on Azure Storage — the read/write/delete logs live
on the blob service, which is a separate diagnostic target. That is why there are
two settings.

Alerts, all notifying `monitoring.action_group_id`:

| Alert | Condition | Default threshold | Default severity |
|---|---|---|---|
| Availability | `Availability` average below threshold over 15m | 99 % | 1 |
| Latency | `SuccessE2ELatency` average above threshold over 15m | 1000 ms | 2 |
| Backup failed | any failed backup job in the last hour | — | 1 |
| Backup RPO | no successful backup within the window | 24h window | 1 |

The two backup alerts are log queries against `AddonAzureBackupJobs`. That table
does not exist until the first backup job reports, so the module sets
`skip_query_validation` — without it the first apply fails on a table that cannot
exist yet. `backup_rpo.window_hours` accepts `1`, `6`, `24` or `48`; Azure Monitor
has no 12-hour alert window.

## Backup

Azure Backup **operational** backup for blobs: continuous, no scheduled job, no
data copied out of the account. Retention is `backup.retention_days`, capped at
360 days by the service (the module validates the company minimum of 7 as well).

| `backup.vault_id` | What the module does |
|---|---|
| `null` (default) | creates its own Backup Vault, grants its identity on the account, then creates the policy and protected instance |
| set | uses the central vault — creates only the policy and protected instance |

**With a central vault, the module does not grant anything.** It did not create
that vault's identity, so under the self-grant rule the grant belongs to the
central assignment layer. Make sure the vault's managed identity already holds the
backup role on this account, or the protected instance fails to create.

`backup.geo_redundant` sets the **Backup Vault's** redundancy (`GeoRedundant`),
not the storage account's replication. Running the account itself in two regions
is `multi_region`, which this module does not implement.

Point-in-time restore is enabled when backup is on, with a window one day shorter
than `blob_soft_delete_days` (Azure requires it to be strictly shorter). That is
why `blob_soft_delete_days` must be at least 2 with backup enabled.

**Restore:** use the Backup Vault's restore experience to recover a container or
the whole account to a point in time. Test a restore before the module is
published, as the Gold standard requires.

## Inputs

| Name | Type | Default | Required |
|---|---|---|---|
| `application_code` | `string` (≤16 lowercase alphanumeric) | — | yes |
| `environment` | `string` (`dev`/`sim`/`uat`/`prd`) | — | yes |
| `location` | `string` | — | yes |
| `object_index` | `string` (3 digits, `000`=random) | `"000"` | no |
| `target_resource_group_name` | `string` | — | yes |
| `company` | `string` | — | yes |
| `owner` | `string` | — | yes |
| `tags` | `map(string)` | `{}` | no |
| `source_repo` | `string` | — | yes (pipeline) |
| `random_name_suffix` | `bool` | `false` | no |
| `access_tier` | `string` (`Hot`/`Cool`/`Cold`) | `"Hot"` | no |
| `blob_soft_delete_days` | `number` (1–365) | `7` | no |
| `container_soft_delete_days` | `number` (1–365) | `7` | no |
| `backup_operator_role_name` | `string` | `"Storage Account Backup Contributor"` | no |
| `networking` | `object` | — | yes |
| `encryption` | `object` | `{ enabled = false }` | no |
| `high_availability` | `object` | `{ enabled = false }` | no |
| `monitoring` | `object` | — | yes |
| `backup` | `object` | `{ enabled = true, retention_days = 30 }` | no |
| `lock` | `object` | `{ enabled = false }` | no |

## Outputs

| Name | Description |
|---|---|
| `id` | Storage account resource ID |
| `name` | Composed account name |
| `primary_blob_endpoint` | Blob service endpoint |
| `primary_file_endpoint` | File service endpoint |
| `primary_dfs_endpoint` | Data Lake service endpoint |
| `identity_principal_id` | Module identity principal ID (null without CMK) |
| `identity_id` | Module identity resource ID (null without CMK) |
| `backup_vault_id` | Vault protecting this account (null when backup is off) |
| `backup_vault_principal_id` | Module-created vault identity (null with a central vault) |
| `private_endpoint_dns` | FQDN + IP pairs for external DNS registration |

No access-key or connection-string outputs: shared-key auth is disabled.

## Testing

```bash
terraform test
```

The suite uses `mock_provider "azurerm"`, so it needs no Azure credentials and
runs in CI. It covers every variable validation, both resource preconditions, and
a full plan of the default and full-CMK configurations.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Notes

- **Out of scope:** Premium accounts and the specialised kinds (`BlockBlobStorage`,
  `FileStorage`, `BlobStorage`). `account_kind` and `account_tier` are fixed at
  `StorageV2` / `Standard`, which is what private endpoints and CMK require.
- **`backup_operator_role_name`** defaults to the Azure built-in role. If the
  deploying service principal may only assign whitelisted custom roles, point this
  at the equivalent custom role. Confirm with the platform team.
- **`infrastructure_encryption_enabled` is create-time only.** It cannot be added
  to an existing account.
- **`.terraform.lock.hcl`** is written and committed by the release pipeline.
- **Before use:** the service assessment (usage guidelines + the per-environment
  custom roles) must be complete.
