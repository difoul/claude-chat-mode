# Project Context — Azure Terraform Module Governance & Delivery Framework

## Status

- [x] TICKET-02 — Module development lifecycle overview (`docs/TICKET-02-module-lifecycle.md`)
- [x] TICKET-03 — Bronze tier delivery standards (`docs/TICKET-03-bronze-tier-standards.md`)
- [x] TICKET-04 — Silver tier delivery standards (`docs/TICKET-04-silver-tier-standards.md`)
- [x] TICKET-05 — Gold tier delivery standards (`docs/TICKET-05-gold-tier-standards.md`)
- [x] TICKET-06 — Platinum tier delivery standards (`docs/TICKET-06-platinum-tier-standards.md`)
- [x] Module development guide — fully reworked (`docs/module-development-guide.md`) *(out-of-scope addition)*
- [ ] TICKET-01 — Service assessment request process

## Current State

All tier standards (Bronze–Platinum) are done and pushed. The **module development guide has been fully reworked** from a design deep-dive — it now covers the module boundary, base variables, the five standard interfaces, identity/role assignments, deployment tracking, and two worked examples. The design work is captured in `development-guide-deep-dive.md` (decisions log).

## Module Development Guide — design decisions (this session)

- **Five standard interfaces, mapped to tiers:** `networking` + `encryption` (Bronze), `high_availability` (Silver), `backup` (Gold), `multi_region` (Platinum). Supporting: `managed_identity` (mostly internal), `lock`. All interfaces are intent-based — the module translates intent into the per-service mechanism. Full variable blocks are defined in the guide.
- **Base variables:** `application_code`, `environment` (validated `dev/sim/uat/prd`), `location`, `object_index` (3 digits, `000`⇒random), `target_resource_group_name` (passed in), `company` + `owner` (governance tags), `tags`, `source_repo` (tracking).
- **Naming:** module composes `<type>-<application_code>-<environment>-<object_index>`; `company` is a tag, not in the name.
- **Identity/RBAC — self-grant rule:** a module assigns a role only to an identity it created, only for a create-time need of its own resources. Everything else lives in a central assignment layer. Safe because the deploying SP's ABAC condition limits assignments to whitelisted custom roles on MIs/SPs. CMK self-grant uses `[ENV] Key Vault Operator`, scoped to the specific key.
- **Boundaries:** keys live in a **separate keys module** (data plane); the service module is control-plane + its own MI + self-grant + private endpoint + tags. Module deploys into an existing RG and subnet (both passed in) — owns neither.
- **Key Vault topology:** one vault per app per environment. Managed HSM is a possible future key source; the encryption interface is designed to stay stable if it switches.
- **Deployment tracking via tags:** `merge(var.tags, governance_tags, tracking_tags)`; tracking/governance win. Tracking tags: `managed_by`, `source_repo`, `module_name`, `module_version` (from `VERSION` file), `deployed_by` (SP object_id). No timestamp tag.
- **Private endpoints:** created by the module, **never** registered in a Private DNS zone — DNS wired externally from the `private_endpoint_dns` output.

## Pending

- **TICKET-01** — Service assessment request process (client-facing: what to submit, how, SLA, outcome).

## Known Issues / Decisions

- **Verify (not a blocker):** confirm `[ENV] Key Vault Operator` includes the key crypto data actions (`keys/wrap/action`, `keys/unwrap/action`, `keys/read`). If management-only, add them — design unchanged either way.
- `random_integer` (and a `random` provider) is now used for `object_index`; a 3-digit random isn't collision-proof for globally-unique names.
- Internal references still as placeholders: *Alerting Severity Levels*, *Data Retention Policy* — links filled in at Confluence publish time.
- `development-guide-deep-dive.md` holds the full decisions log behind the guide rewrite.

## Last Updated

2026-06-04
