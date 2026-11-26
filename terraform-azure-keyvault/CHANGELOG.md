# Changelog

All notable changes to this module are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this module follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Add every change under `[Unreleased]`. The release pipeline picks the version,
writes `VERSION` and turns `[Unreleased]` into the released section — see
*Versioning and Changelog* in the Module Development Guide.

## [Unreleased]

## [0.2.0] - 2026-11-26

Gold tier. Not breaking: existing 0.1.0 calls plan with only a tag change. See
*Upgrade guide — 0.1.0 (Bronze) → 0.2.0 (Gold)* in the README.

### Added

- Optional `monitoring` input (default `null`). When set, the module creates:
  - a diagnostic setting sending `AuditEvent` logs (always) and
    `AzurePolicyEvaluationDetails` (opt-in) plus `AllMetrics` to the workspace;
  - metric alerts on availability (< 99 %), latency (> 1000 ms) and
    saturation (> 75 %);
  - a log alert on any delete or purge of the vault or of a key, secret or
    certificate — Key Vault's replacement for the Gold backup-health alerts.
- `diagnostic_setting_id` output.
- README sections: *Monitoring*, *Data protection and recovery* (recovery
  runbook and the restore test required before publishing) and the upgrade guide.
- `examples/basic` and `examples/gold`.
- `tests/validation.tftest.hcl`: every variable validation, plus plans with and
  without monitoring, on a mocked provider.

### Changed

- `module_version` tag on the vault and private endpoint becomes `0.2.0`
  (in-place update).

## [0.1.0] - 2026-07-26

Bronze tier. First version.

### Added

- Key Vault with RBAC authorization, purge protection, soft delete
  (`soft_delete_retention_days`, 7–90, default 90), public network access
  disabled and network ACLs defaulting to `Deny`.
- `networking` interface: one private endpoint on the `vault` sub-resource,
  optional static IP, no Private DNS zone group; `private_endpoint_dns` output
  for external DNS registration. A non-null `integration_subnet_id` is
  rejected, since Key Vault is PE-only.
- `lock` interface (`CanNotDelete` / `ReadOnly`).
- Composed name `kv-<application_code>-<environment>-<object_index>` with the
  24-character limit enforced, governance and tracking tags.

[Unreleased]: https://<host>/terraform-azure-keyvault/compare/v0.2.0...HEAD
[0.2.0]: https://<host>/terraform-azure-keyvault/compare/v0.1.0...v0.2.0
[0.1.0]: https://<host>/terraform-azure-keyvault/releases/tag/v0.1.0
