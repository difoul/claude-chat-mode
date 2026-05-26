---
name: project-context
description: Azure Terraform Module Program — documentation-only project covering governance and delivery framework across Bronze/Silver/Gold/Platinum tiers
metadata: 
  node_type: memory
  type: project
  originSessionId: f38f1edf-87dc-4463-98ef-c6bf88076ad4
---

**Project:** Azure Terraform Module Program — Governance & Delivery Framework

**Why:** Enable application teams to onboard services correctly and give the platform team a clear standard for building and evolving modules consistently.

**Scope:** Documentation only — no actual module builds in this project.

**Tier model:**
- Bronze — MVP, security baseline, no monitoring, no backup
- Silver — High availability + basic monitoring (alerts, diagnostics), no backup
- Gold — Backup & recovery + extended monitoring (backup health metrics and alerts)
- Platinum — Multi-region + full monitoring (cross-region dashboards, distributed alerts); backup carries over from Gold

**JIRA Epic:** Azure Terraform Module Program — Governance & Delivery Framework

**Tickets and status (as of 2026-05-21):**
- TICKET-01: Service assessment request process — Not started
- TICKET-02: Module development lifecycle overview — Done → `docs/TICKET-02-module-lifecycle.md`
- TICKET-03: Bronze tier delivery standards — Done → `docs/TICKET-03-bronze-tier-standards.md`
- TICKET-04: Silver tier delivery standards — Not started
- TICKET-05: Gold tier delivery standards — Not started
- TICKET-06: Platinum tier delivery standards — Not started

**Working directory:** `/opt/ws/azure/claude-chat-mode/`
**Docs folder:** `docs/` — all ticket documents saved here as markdown files.

**Additional documents:**
- `docs/module-development-guide.md` — Global development guide for the platform team, covering all four tiers (Bronze → Platinum). Includes mandatory variables, forbidden configurations, and done criteria per tier. Not tied to a specific ticket.

**Scope clarification (2026-05-21):** Delivery standards and development guidelines are a single global document covering all tiers — not included in per-tier ticket documents. Tier tickets (TICKET-03 to 06) contain only the user guide and Terraform usage examples for that tier.

**How to apply:** When picking up a ticket, check this file for current status and the docs folder for existing drafts.
