# Changelog

All notable changes to this module are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this module follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Add every change under `[Unreleased]`. The release pipeline picks the version,
writes `VERSION` and turns `[Unreleased]` into the released section — see
*Versioning and Changelog* in the Module Development Guide.

## [Unreleased]

### Added

- `tests/key_opts.tftest.hcl`: the `key_opts` defaults per key type and the
  operation validation, on a mocked provider.

### Changed

- `key_opts` now defaults to every operation the key type supports, instead of
  `["unwrapKey", "wrapKey"]`: all six (`decrypt`, `encrypt`, `sign`, `unwrapKey`,
  `verify`, `wrapKey`) for RSA keys, `sign` and `verify` for EC keys.
  **Existing keys that rely on the default get the extra operations on the next
  apply**, as an in-place update of the key — check that the plan says
  *update in-place*, not *replace*. To keep a key limited to CMK use, set
  `key_opts = ["unwrapKey", "wrapKey"]` explicitly.

## [0.1.1] - 2026-11-26

Documentation only. No change to resources or inputs.

### Added

- README *Tier* section: the key follows its vault's tier (Gold with
  `terraform-azure-keyvault` 0.2.0 or later and `monitoring` set).
- README *Recovery* section: recover a deleted key, re-enable a disabled key,
  back up a key before a risky change.

### Changed

- `module_version` tag on the key becomes `0.1.1` (in-place update). A migrated
  key with no expiration date is denied this update by policy — set an expiry
  first, as described under *Migrating keys* in the README.

### Fixed

- The migration example pointed to `ref=v0.2.0`, a version that does not exist.

## [0.1.0] - 2026-07-30

First version.

### Added

- Key Vault key (`RSA`, `RSA-HSM`, `EC`, `EC-HSM`) in an existing vault, with
  `wrapKey` / `unwrapKey` as the default operations.
- Automatic rotation policy, on by default (`P90D` expiry, rotate `P30D`
  before).
- Expiration date always set at creation (`expiration_days`, defaulting to the
  rotation window, or 365 days without rotation), so the key meets the
  "keys should have an expiration date" deny policy.
- `name_override` to adopt legacy keys under their original name, with the
  migration procedure in the README.
- Outputs: `key_id` (versionless, for the `encryption` interface), `id`,
  `version`, `expiration_date`, `resource_id` and `key_resource_id` (the ARM ID
  a self-grant scopes to).

[Unreleased]: https://<host>/terraform-azure-keyvault-key/compare/v0.1.1...HEAD
[0.1.1]: https://<host>/terraform-azure-keyvault-key/compare/v0.1.0...v0.1.1
[0.1.0]: https://<host>/terraform-azure-keyvault-key/releases/tag/v0.1.0
