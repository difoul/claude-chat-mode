# terraform-azure-keyvault-key

Creates one key inside an existing Key Vault. This is the **keys module** (data
plane) referenced by the development guide — key creation is deliberately kept
out of the vault module so an empty vault never drags the data-plane role along.

The key produced here is what a service consumes through the `encryption`
(customer-managed key) interface: pass this module's `key_id` output into the
service module's `encryption.key_id`.

## Tier

**Follows its vault (Gold with `terraform-azure-keyvault` ≥ 0.2.0).** A key is a
data-plane object inside a vault, so none of the tier interfaces sit on the key
itself:

| Interface | Where it lives |
|---|---|
| `networking` | the vault's private endpoint |
| `high_availability`, `multi_region` | built into the vault |
| monitoring | the vault's diagnostic setting and alerts — including the **deletion alert**, which covers this key |
| `backup` | the vault's soft delete and purge protection, plus the recovery steps in [Recovery](#recovery) |

So this module adds no Gold resources. A key is "Gold" when it lives in a vault
deployed by `terraform-azure-keyvault` 0.2.0 or later **with `monitoring` set**.

## Prerequisites

- The **vault already exists** (deploy `terraform-azure-keyvault` first) and its
  `id` is passed in as `key_vault_id`.
- The **deploying SP already holds `[ENV] Key Vault Operator`** on the vault.
  That grant is a central, once-per-vault step (central assignment layer), not
  something this module performs. This module creates no identity and no role
  assignment.

> Confirm `[ENV] Key Vault Operator` includes the key crypto data actions
> (`keys/wrap/action`, `keys/unwrap/action`, `keys/read`). If it is
> management-only, add them, or key creation fails at apply time.

## Rotation

By default the key has an automatic rotation policy (rotate 30 days before a
90-day expiry). Consumers should reference the **versionless** `key_id` output so
they pick up new versions automatically. To pin a specific version instead, use
the `id` output and disable rotation.

> **Rotation depends on the expiry.** The policy rotates a given time *before
> expiry*, and [Azure only fires that trigger if the key itself carries an
> expiration date](https://learn.microsoft.com/azure/key-vault/keys/how-to-configure-key-rotation#key-rotation-policy).
> A key with no expiry never rotates, however the policy is configured. See
> [Expiry](#expiry).

> **Note:** the rotation-policy notification (`notify_before_expiry`) is set to the
> same lead time as `rotation.time_before_expiry`. The key rotates and the expiry
> event notification fires at the same point before expiry. If you need the alert
> to fire earlier than the rotation, split it into its own knob in `variables.tf`.

## Expiry

Every key this module creates carries an **expiration date**. This is not
optional: the company assigns the Azure built-in policy *Key Vault keys should
have an expiration date* (`152b15f7-8e1f-4c1f-ab71-8c010ba5dbc0`) with effect
**Deny**, so a key created or updated without an expiry is rejected with a 403.

A rotation policy alone does **not** satisfy the policy. Terraform creates the
key first and sets the rotation policy afterwards, so the create call itself
carries no expiry and is denied before the rotation policy is ever applied. The
module therefore sets `expiration_date` explicitly.

It does so with `timeadd(plantimestamp(), ...)` — a window measured from the
moment of creation, not a fixed date. Paired with the `ignore_changes` below,
only the **create** call ever reads that value, so a key is born with a full
window ahead of it on every path that creates one: first apply, forced
replacement, `terraform apply -replace`, or a key deleted out of band and
rebuilt. A date frozen at first creation would go stale and eventually recreate
the key with an expiry already in the past — a 403 at the worst possible moment.

> A moving value in a resource argument normally causes a permanent diff. It
> does not here, and the `ignore_changes` that prevents it is required anyway
> for the rotation reason below. The two go together: don't change one without
> the other.

How long the first version lives:

| `rotation.enabled` | `expiration_days` | First version expires after |
|---|---|---|
| `true` (default) | unset | `rotation.expire_after`, e.g. 90 days |
| `true` | set | `expiration_days` |
| `false` | unset | 365 days |
| `false` | set | `expiration_days` |

Because `expire_after` is what the expiry is derived from, it must be written in
**whole days** (`P90D`) and be at least `P28D` — Azure's minimum rotation window.
Months and years forms (`P3M`, `P1Y`) are rejected by validation.

> **`expiration_days` is create-time only.** After the first rotation the
> rotation policy owns the expiry — it stamps `expire_after` on each new version.
> The module ignores `expiration_date` (`lifecycle.ignore_changes`) so Terraform
> does not keep pushing the original seed date, by then in the past, back onto
> the current version. The practical consequence: raising `expiration_days` on an
> existing key changes nothing. To change how long versions live, change
> `rotation.expire_after` — that applies from the next rotation onward.

> **If the policy also enforces a minimum lifetime** (*Keys should have more than
> the specified number of days before expiration*), keep `expiration_days` above
> that threshold, otherwise the create is denied for being too close to expiry.

> **Note:** for production, prefer a `premium` vault with `key_type = "RSA-HSM"` so
> the key is HSM-backed (FIPS 140-validated), per the Microsoft security baseline
> (MCSB DP-8). The `-HSM` key types require the target vault to be `premium`.

## Usage

```hcl
module "keyvault" {
  source = "git::https://<host>/terraform-azure-keyvault.git?ref=v0.2.0"
  # ... see that module's README ...
}

module "cmk" {
  source = "git::https://<host>/terraform-azure-keyvault-key.git?ref=v0.1.1"

  application_code = "myapp"
  environment      = "prd"

  key_vault_id = module.keyvault.id

  company = "contoso"
  owner   = "platform-team"

  key_type = "RSA-HSM" # HSM-backed; requires a premium vault
  key_size = 3072

  rotation = {
    enabled            = true
    expire_after       = "P90D"
    time_before_expiry = "P30D"
  }

  # source_repo is set by the pipeline via TF_VAR_source_repo.
}

# Hand the versionless key to a service's encryption interface.
module "postgres" {
  source = "git::https://<host>/terraform-azure-postgresql.git?ref=v1.0.0"
  # ...
  encryption = {
    enabled = true
    key_id  = module.cmk.key_id          # data-plane URI, used by the service
    key_resource_id = module.cmk.key_resource_id # ARM ID, used by the self-grant
  }
}
```

## Inputs

| Name | Type | Default | Required |
|---|---|---|---|
| `application_code` | `string` | — | yes |
| `environment` | `string` (`dev`/`sim`/`uat`/`prd`) | — | yes |
| `name_override` | `string` (migration only) | `null` | no |
| `object_index` | `string` (3 digits, `000`=random) | `"000"` | no |
| `company` | `string` | — | yes |
| `owner` | `string` | — | yes |
| `tags` | `map(string)` | `{}` | no |
| `source_repo` | `string` | — | yes (pipeline) |
| `key_vault_id` | `string` | — | yes |
| `key_type` | `string` (`RSA`/`RSA-HSM`/`EC`/`EC-HSM`) | `"RSA"` | no |
| `key_size` | `number` (`2048`/`3072`/`4096`) | `3072` | no |
| `curve` | `string` (`P-256`/`P-256K`/`P-384`/`P-521`) | `"P-256"` | no |
| `key_opts` | `list(string)` | `["unwrapKey","wrapKey"]` | no |
| `expiration_days` | `number` (28–3650) | rotation window, else 365 | no |
| `rotation` | `object` | rotate P30D before P90D expiry | no |

## Outputs

| Name | Description |
|---|---|
| `id` | Versioned key ID (pin a version) |
| `key_id` | Versionless key ID (auto-rotate) — feed to `encryption.key_id` |
| `name` | Composed key name |
| `version` | Current key version |
| `expiration_date` | Expiry of the current key version, as Azure reports it |
| `resource_id` | Versioned Azure resource ID (one key version) |
| `key_resource_id` | Versionless Azure resource ID — feed to `encryption.key_resource_id` for RBAC scoping |

## Migrating keys from the legacy module

A Key Vault key **cannot be renamed**. Keys created by the legacy vault module
follow `cmk-<application_code>-<environment>-<object_index>-<key_index>`, which
does not match this module's naming convention — so a plain migration plans a
destroy/recreate, and recreating a CMK breaks everything encrypted with it.

Migrate each legacy key like this:

1. Declare one module block per legacy key and pin its original name with
   `name_override`:

   ```hcl
   module "cmk_01" {
     source = "git::https://<host>/terraform-azure-keyvault-key.git?ref=v0.1.1"

     name_override = "cmk-myapp-prd-001-01" # exact legacy name

     application_code = "myapp"
     environment      = "prd"
     key_vault_id     = module.keyvault.id
     company          = "contoso"
     owner            = "platform-team"

     # Match the EXISTING key's attributes — key_type and key_size also
     # force replacement if they differ (e.g. legacy RSA 2048 vs the
     # module default of 3072).
     key_type = "RSA"
     key_size = 2048
   }
   ```

2. Move the state entry from the old module address (or re-import):

   ```hcl
   moved {
     from = module.old_keyvault.azurerm_key_vault_key.cmk[0]
     to   = module.cmk_01.azurerm_key_vault_key.this
   }
   ```

   If the old module lives in a different state, use `terraform state rm` there
   and an `import` block here instead (import the **versionless** key ID,
   `https://<vault>.vault.azure.net/keys/<name>`).

3. Run `terraform plan` and confirm **no destroy/replace** — only in-place
   updates (tags, rotation policy) are acceptable. If the legacy key has no
   rotation policy and you don't want one added, set `rotation = { enabled = false }`.

   The module ignores `expiration_date` (`lifecycle.ignore_changes`), so a
   migrated key keeps the expiry it already has and the plan shows no change on
   it. See [Expiry](#expiry).

4. **Check the legacy key actually has an expiry.** Because the module ignores
   `expiration_date`, importing a key does not add one. A legacy key with no
   expiry stays non-compliant, and the next update to it — even a tag change —
   is denied by the policy. Set one on the key before or after the import:

   ```shell
   az keyvault key set-attributes --vault-name <vault> --name cmk-myapp-prd-001-01 \
     --expires "$(date -u -d '+90 days' +%Y-%m-%dT%H:%M:%SZ)"
   ```

   Then run `terraform plan` again and confirm it is still clean.

New keys should not set `name_override`; they get the standard convention.

## Recovery

Losing a CMK makes everything encrypted with it unreadable, so know these steps
before you need them. The full runbook, including how to test it, is in the
`terraform-azure-keyvault` README under *Data protection and recovery*.

**The key was deleted.** The vault enforces soft delete and purge protection, so
the key — with all its versions — is recoverable for the vault's
`soft_delete_retention_days` (default 90):

```bash
az keyvault key list-deleted --vault-name <vault>
az keyvault key recover      --vault-name <vault> --name <key>
```

Then run `terraform plan`. It should show no changes: the recovered key has the
same name, ID and versions. Do **not** apply before recovering — Terraform would
try to create a new key with the same name, which fails while the deleted one is
still held by soft delete, and would not bring back the original key material
anyway.

**The key was disabled.** Services using it lose access as soon as their cached
key expires. Re-enable it:

```bash
az keyvault key set-attributes --vault-name <vault> --name <key> --enabled true
```

**Before a risky change** (moving the key, changing `key_type`, anything that
plans a replace): take an offline backup first. A replace destroys the old key
material, and a new key cannot decrypt data wrapped by the old one.

```bash
az keyvault key backup  --vault-name <vault> --name <key> --file <key>.blob
az keyvault key restore --vault-name <vault> --file <key>.blob
```

A backup restores only into a vault in the same subscription and geography, and
it is a snapshot — versions created by rotation after the backup are not in it.

**Rotation does not lose data.** Old versions stay in the vault and can still
unwrap data encrypted with them; only the current version is used for new
wrapping.

## Changelog

- **0.1.1** — documentation only: tier statement and recovery steps. No change to
  resources or inputs. The `module_version` tag on the key changes to `0.1.1`
  (in-place update) — a migrated key with no expiration date is denied that
  update by policy, so set one first as described under *Migrating keys*.

## Notes

- `location` and `target_resource_group_name` do not apply — the key lives in the
  vault, which already owns region and resource group.
- **`.terraform.lock.hcl`** is written and committed by the release pipeline.
