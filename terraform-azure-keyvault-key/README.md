# terraform-azure-keyvault-key

Creates one key inside an existing Key Vault. This is the **keys module** (data
plane) referenced by the development guide — key creation is deliberately kept
out of the vault module so an empty vault never drags the data-plane role along.

The key produced here is what a service consumes through the `encryption`
(customer-managed key) interface: pass this module's `key_id` output into the
service module's `encryption.key_id`.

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

> **Note:** the rotation-policy notification (`notify_before_expiry`) is set to the
> same lead time as `rotation.time_before_expiry`. The key rotates and the expiry
> event notification fires at the same point before expiry. If you need the alert
> to fire earlier than the rotation, split it into its own knob in `variables.tf`.

> **Note:** for production, prefer a `premium` vault with `key_type = "RSA-HSM"` so
> the key is HSM-backed (FIPS 140-validated), per the Microsoft security baseline
> (MCSB DP-8). The `-HSM` key types require the target vault to be `premium`.

## Usage

```hcl
module "keyvault" {
  source = "git::https://<host>/terraform-azure-keyvault.git?ref=v0.1.0"
  # ... see that module's README ...
}

module "cmk" {
  source = "git::https://<host>/terraform-azure-keyvault-key.git?ref=v0.1.0"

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
    key_id  = module.cmk.key_id
  }
}
```

## Inputs

| Name | Type | Default | Required |
|---|---|---|---|
| `application_code` | `string` | — | yes |
| `environment` | `string` (`dev`/`sim`/`uat`/`prd`) | — | yes |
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
| `rotation` | `object` | rotate P30D before P90D expiry | no |

## Outputs

| Name | Description |
|---|---|
| `id` | Versioned key ID (pin a version) |
| `key_id` | Versionless key ID (auto-rotate) — feed to `encryption.key_id` |
| `name` | Composed key name |
| `version` | Current key version |
| `resource_id` | Azure resource ID (RBAC scoping) |

## Notes

- `location` and `target_resource_group_name` do not apply — the key lives in the
  vault, which already owns region and resource group.
- **`.terraform.lock.hcl`** is written and committed by the release pipeline.
