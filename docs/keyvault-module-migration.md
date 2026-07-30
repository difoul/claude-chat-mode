# Migrating to the new Key Vault modules

## What changed

The old Key Vault module did two jobs: it created the vault **and** the keys
inside it. The new version splits that in two:

| Module | What it does |
|---|---|
| `terraform-azure-keyvault` | Creates the vault and its private endpoint. Nothing else. |
| `terraform-azure-keyvault-key` | Creates one key inside an existing vault. One module block per key. |

**Why we split it.** A vault with no keys no longer needs data-plane rights, keys
can be added or rotated without touching the vault, and each key gets its own
lifecycle. It also matches how every other module in the catalogue is built: one
module, one resource.

> **The good news:** nothing is destroyed and nothing is recreated. This is a
> code and state change only. Your vault and your keys stay exactly where they
> are, with the same names and the same key material.

## What you have to do

Roughly: replace one module block with two (or more), then tell Terraform that
the existing resources moved to their new address.

| Old | New |
|---|---|
| One `module "keyvault"` block with key settings inside | One `module "keyvault"` block + one `module "cmk_XX"` block per key |
| Keys named by the old convention | Same names, kept with `name_override` |
| Key settings passed as a list/map | Key settings passed per module block |

## Before you start

- [ ] Note the **exact name** of every existing key (Azure Portal → your vault → Keys).
- [ ] Note each key's **type and size** (for example `RSA` / `2048`).
- [ ] Check the deploying service principal still holds `[ENV] Key Vault Operator` on the vault.
- [ ] Make sure your working directory is clean and the current plan is empty
      (migrate from a known-good state, not on top of pending changes).

> Do this on one non-production environment first. Once the plan comes back
> clean there, repeat the same steps for the other environments.

## Step 1 — Your current code

This is what you have today:

<!-- PASTE YOUR OLD EXAMPLE HERE -->

## Step 2 — Point the vault at the new module version

Bump the `ref` and remove everything that used to describe keys. The vault
module no longer accepts those inputs.

<!-- PASTE YOUR NEW VAULT EXAMPLE HERE -->

## Step 3 — Declare one block per existing key

Add one `terraform-azure-keyvault-key` block for each key you listed earlier.

Two things matter here:

1. **`name_override` must be the exact current name of the key.** A Key Vault
   key cannot be renamed. The new module has its own naming convention, so
   without `name_override` Terraform would plan to destroy the old key and
   create a new one — and a recreated key can no longer decrypt anything that
   was encrypted with it.
2. **`key_type` and `key_size` must match the existing key.** These also force a
   replacement if they differ. The module default is `RSA` / `3072`; many older
   keys are `RSA` / `2048`.

<!-- PASTE YOUR NEW KEY EXAMPLE HERE -->

> `name_override` is for migration only. Any key you create from now on should
> leave it out and take the standard name.

## Step 4 — Move the state

Terraform still tracks your key under its old address. Tell it the resource
moved, so it updates the address instead of recreating the resource.

If the old module is in the **same state file**, add a `moved` block per key:

```hcl
moved {
  from = module.keyvault.azurerm_key_vault_key.cmk[0]
  to   = module.cmk_01.azurerm_key_vault_key.this
}
```

The same applies to the vault itself if its address changed.

If the old module is in a **different state file**, remove it there
(`terraform state rm`) and import it here instead, using the versionless key ID:

```hcl
import {
  to = module.cmk_01.azurerm_key_vault_key.this
  id = "https://<vault-name>.vault.azure.net/keys/<key-name>"
}
```

## Step 5 — Plan and check

Run `terraform plan` and read it carefully. The rule is simple:

| In the plan | Verdict |
|---|---|
| No changes | Perfect. |
| Tag updates | Fine — the new module stamps tracking tags. |
| Rotation policy added | Fine, if you want rotation. To keep the key as-is, set `rotation = { enabled = false }`. |
| **Any destroy, replace, or "forces replacement"** | **Stop.** Do not apply. See below. |

> Never apply a plan that replaces a key. Recreating a customer-managed key
> makes everything encrypted with it unreadable.

If you see a replacement, check in this order: the name in `name_override`, then
`key_type`, then `key_size`. One of the three does not match the live key.

Once the plan is clean, apply. Then remove the `moved` or `import` blocks in a
follow-up commit — they have done their job.

## Questions we get asked

**Will my applications lose access to the key during the migration?**
No. Nothing is recreated, so the key ID and the key material do not change.

**Do I have to migrate all my keys at once?**
Yes, if they were all created by the old module block. Terraform manages them
together, so leaving one behind means Terraform plans to delete it.

**My key has an expiry date I never set. Is that a problem?**
No. The new module ignores `expiration_date` on migrated keys on purpose,
because the rotation policy stamps it on each version. Your key keeps the date
it has and the plan shows no change on it.

**My key has no expiry date at all. Is that a problem?**
Yes. Company policy denies any key created or updated without an expiry, so the
next change to that key — even a tag — is rejected. Importing it does not fix
this, because the module ignores `expiration_date` on keys it did not create.
Set a date on the key yourself, then re-run the plan:

```shell
az keyvault key set-attributes --vault-name <vault> --name <key-name> \
  --expires "$(date -u -d '+90 days' +%Y-%m-%dT%H:%M:%SZ)"
```

New keys created by the module always get an expiry, so this only affects
migrated ones.

**Can I take the chance to change the key type or size?**
No — not during the migration. Those changes replace the key. If you need a
stronger key, add a **new** key alongside the old one and re-encrypt in a
separate, planned exercise.

**Who grants access to the vault?**
Nobody on your side. The `[ENV] Key Vault Operator` role and the application
identity access are granted centrally, once per vault. Neither module creates
role assignments.

## Need help

Contact the platform team before applying if anything in the plan surprises you.
A wrong apply on a Key Vault key is not reversible.
