# Context

I am in a middle/large company working as an Azure Solution Architect.
I am responsible for providing application teams Terraform modules for Azure Services.

Before providing a module, the security team must first do a service assessment to define usage guidelines and the custom role related to the service.

# Module Delivery Tiers

Modules are delivered progressively through four readiness tiers:

- **Bronze** — MVP meeting security baseline requirements. No monitoring at this stage.
- **Silver** — High Availability + baseline monitoring (minimum alerts and diagnostic settings).
- **Gold** — Backup and recovery + extended monitoring (backup health metrics and alerts).
- **Platinum** — Multi-region + full monitoring (cross-region observability, dashboards, distributed alerting).

Each tier (Bronze through Platinum) includes:
- Delivery standards and what "done" means for that tier
- User guide (created at Bronze, updated at each subsequent tier)
- Terraform usage examples
- Update guide from the previous tier (Silver onward)

# What is Asked of Me

1. Document how application teams can request a service assessment from the security team (client-facing only).
2. Document the full development lifecycle of the module across all tiers.

# JIRA Planning

## Epic
**Title:** Azure Terraform Module Program — Governance & Delivery Framework

**Goal:** Enable application teams to understand how to onboard a service, and give the platform team a clear standard to build and evolve Terraform modules consistently.

## Tickets

**TICKET-01** — Document the service assessment request process (client-facing)
Document for application teams: what information to provide, how to submit the request, and what to expect (review steps, SLA, outcome notification).

**TICKET-02** — Document the Terraform module development lifecycle overview
High-level document describing the full lifecycle from security approval through Bronze, Silver, Gold, and Platinum tiers.

**TICKET-03** — Document Bronze tier module delivery standards (MVP / security baseline)
Security requirements, mandatory variables, forbidden configurations. Includes user guide and Terraform usage examples.

**TICKET-04** — Document Silver tier module delivery standards (High Availability + baseline monitoring)
HA requirements and patterns, baseline monitoring standards. Includes updated user guide, Terraform usage examples, and Bronze→Silver update guide.

**TICKET-05** — Document Gold tier module delivery standards (Backup + extended monitoring)
Backup requirements, retention policies, recovery patterns, extended monitoring. Includes updated user guide, Terraform usage examples, and Silver→Gold update guide.

**TICKET-06** — Document Platinum tier module delivery standards (Multi-region + full monitoring)
Multi-region architecture, failover requirements, full observability. Includes updated user guide, Terraform usage examples, and Gold→Platinum update guide.

---

# Session Memory

## Decisions Made
- Tier naming chosen: **Bronze / Silver / Gold / Platinum** (over Foundation/Resilient/... and Core/Available/...)
- Security documentation scope: **client-facing only** — no internal security team process documentation
- Monitoring starts at **Silver**, extended at Gold, completed at Platinum. Bronze is monitoring-free.
- Backup starts at **Gold**. Platinum carries it over with no changes.
- Each tier ticket (TICKET-03 to 06) includes: delivery standards, user guide, Terraform usage examples, and update guide (Silver onward).
- Module delivery tickets (actual builds) excluded from this JIRA plan — scope is documentation only.
- Documentation platform: **Confluence**
- Documentation tone: **plain language**, short sentences, simple words — written for application teams, not architects.
- Stage details always include explicit **Monitoring** and **Backup** sections, even when the answer is "None at this stage."
- All ticket documents are saved as markdown files under `docs/` in the working directory.

## Ticket Status (as of 2026-05-18)

| Ticket | Title | Status | File |
|---|---|---|---|
| TICKET-01 | Service assessment request process | Not started | — |
| TICKET-02 | Module development lifecycle overview | **Done** | `docs/TICKET-02-module-lifecycle.md` |
| TICKET-03 | Bronze tier delivery standards | Not started | — |
| TICKET-04 | Silver tier delivery standards | Not started | — |
| TICKET-05 | Gold tier delivery standards | Not started | — |
| TICKET-06 | Platinum tier delivery standards | Not started | — |

## Next Steps
- Draft TICKET-01 (service assessment request process)
- Draft TICKET-03 (Bronze tier delivery standards)

---

# Project Memory

Memory files are stored locally under `.claude/memory/` for portability. On a new machine, load this file first — it is the single source of truth.

| File | Purpose |
|---|---|
| `.claude/memory/MEMORY.md` | Index of all memory files |
| `.claude/memory/user-profile.md` | User role and audience context |
| `.claude/memory/project-context.md` | Full project state, ticket status, file paths |
| `.claude/memory/feedback-writing.md` | Writing style rules (plain language, Confluence, Monitoring/Backup sections) |
