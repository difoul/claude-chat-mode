# terraform-azure-keyvault

Deploys one Azure Key Vault per application per environment. The module is
**control plane only**: it creates the vault and its private endpoint, and stamps
tracking tags. It does **not** create keys, a managed identity, or any role
assignment. Those live elsewhere:

- **Keys** are created by the separate `terraform-azure-keyvault-key` module.
- **Access** (the deploying SP's `[ENV] Key Vault Operator`, and app-identity
  secret/crypto access) is granted once per vault by the **central assignment
  layer**.

## Tier

Bronze. Key Vault is zone-redundant by design, so `high_availability` is built
in; it is the key store, so it has no `encryption` (CMK) interface; it protects
data with soft delete and purge protection rather than a Backup Vault, so it has
no `backup` interface; and it geo-replicates automatically, so there is no
`multi_region` interface. The only standard interface it implements is
`networking`, plus the supporting `lock`.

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
  source = "git::https://<host>/terraform-azure-keyvault.git?ref=v0.1.0"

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

  lock = {
    enabled = true
    level   = "CanNotDelete"
  }

  # source_repo is set by the pipeline via TF_VAR_source_repo.
}
```

Register DNS from the output:

```hcl
# Feed module.keyvault.private_endpoint_dns into your Private DNS registration.
output "kv_dns" {
  value = module.keyvault.private_endpoint_dns
}
```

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

## Outputs

| Name | Description |
|---|---|
| `id` | Key Vault resource ID |
| `name` | Composed vault name |
| `vault_uri` | Data-plane URI |
| `tenant_id` | Tenant ID |
| `private_endpoint_dns` | FQDN + IP pairs for external DNS registration |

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
