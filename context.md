# Project Context — Azure Terraform Module Governance & Delivery Framework

## Status

- [x] TICKET-02 — Module development lifecycle overview (`docs/TICKET-02-module-lifecycle.md`)
- [x] TICKET-03 — Bronze tier delivery standards (`docs/TICKET-03-bronze-tier-standards.md`)
- [x] Module development guide (`docs/module-development-guide.md`) *(out-of-scope addition)*
- [ ] TICKET-01 — Service assessment request process
- [ ] TICKET-04 — Silver tier delivery standards
- [ ] TICKET-05 — Gold tier delivery standards
- [ ] TICKET-06 — Platinum tier delivery standards

## Current State

Two of six tickets are done. TICKET-02 covers the full module lifecycle from security approval through all four tiers. TICKET-03 covers Bronze: user guide, required variables, Terraform usage examples, and a feature availability table. An additional development guide was produced covering module structure, naming, versioning, variables, outputs, forbidden configurations, and code quality rules.

## In Progress

Nothing actively in progress.

## Pending

- **TICKET-01** — Service assessment request process (client-facing: what to submit, how, SLA, outcome)
- **TICKET-04** — Silver tier delivery standards (HA + baseline monitoring, Bronze→Silver update guide)
- **TICKET-05** — Gold tier delivery standards (backup + extended monitoring, Silver→Gold update guide)
- **TICKET-06** — Platinum tier delivery standards (multi-region + full monitoring, Gold→Platinum update guide)

## Known Issues / Decisions

- TICKET-01 is still not started despite being listed as a next step since 2026-05-18 — no blocker identified.
- `docs/module-development-guide.md` was produced outside the original JIRA scope. Not tracked as a ticket. Treat it as a companion reference for platform engineers.
- Bronze tier user guide (`TICKET-03-bronze-tier-standards.md`) uses generic `<service>` placeholders — module-specific values filled in when each real module is published.
- Monitoring and Backup sections are always explicit in tier documents, even when the answer is "None at this stage."

## Last Updated

2026-05-26
