# Changelog

All notable changes to this module are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this module follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Add every change under `[Unreleased]`. The release pipeline picks the version,
writes `VERSION` and turns `[Unreleased]` into the released section — see
*Versioning and Changelog* in the Module Development Guide.

## [Unreleased]

## [0.1.0] - 2026-07-26

Gold tier. First version.

### Added

- StorageV2 / Standard account with public network access disabled, TLS 1.2,
  HTTPS only, shared keys disabled, no public blob access, infrastructure
  encryption, no cross-tenant replication, and blob and container soft delete
  always on.
- `networking` interface: private endpoints for `blob` and `file` by default
  (`queue`, `table`, `dfs` on request), no Private DNS zone group.
- `encryption` interface: customer-managed key through the module's own
  user-assigned identity, self-granted on the key (`key_resource_id`).
- `high_availability` interface: LRS → ZRS.
- `monitoring`: diagnostic settings on the account and the blob service,
  availability and latency alerts.
- `backup` interface: operational blob backup through Azure Backup, on the
  module's own Backup Vault or a central one, with point-in-time restore;
  backup-failed and RPO alerts.
- `examples/basic`, `examples/gold` and `tests/validation.tftest.hcl`.

[Unreleased]: https://<host>/terraform-azure-storage/compare/v0.1.0...HEAD
[0.1.0]: https://<host>/terraform-azure-storage/releases/tag/v0.1.0
