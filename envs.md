# Azure Landing Zone — Environments Guide

> **Audience:** Application teams building and deploying workloads in our Azure landing zone.
> **Purpose:** Define the role of each of our four environments (`dev`, `sim`, `uat`, `exp`) so teams use the right environment for the right activity.

> ⚠️ **Tenant context — read first.** All four environments (`dev`, `sim`, `uat`, `exp`) live in the **production tenant** and are governed accordingly: only **security-assessed, validated Azure services** may be used, and **Azure Policy blocks forbidden configurations** in every environment — including `dev`.
>
> **Free experimentation, POCs and prototyping happen in a separate dedicated tenant**, *not* in `dev`. If you want to trial an unvalidated service or build a throwaway proof-of-concept, use the **POC tenant** — not the environments described here.

---

## TL;DR

| Env | Name | Role | Who deploys | How | In pipeline? |
|-----|------|------|-------------|-----|--------------|
| **dev** | Development | Governed dev workspace using validated services only | Application teams | Azure Portal (click-ops) | ❌ No |
| **sim** | Simulation | Production-like simulation **and** IaC source-of-truth | Application teams | Infrastructure as Code (IaC) only | ✅ Source |
| **uat** | User Acceptance / Pre-production | Pre-prod validation & acceptance | OPS team | IaC promoted from `sim` | ✅ Yes |
| **exp** | Exploitation / Production | Live production serving real users | OPS team | IaC promoted from `uat` | ✅ Yes |

**Promotion flow:**

```
  POC tenant  ·  (separate tenant — free experimentation, prototyping)

  ── production tenant ───────────────────────────────────────────

        ┌─────────┐
        │   dev   │  (dev workspace — not promoted)
        └─────────┘

  sim  ───────►  uat  ───────►  exp
 (IaC source)  (pre-prod)    (production)
```

> 💡 `dev` is intentionally **outside** the promotion chain. The "real" delivery pipeline begins at `sim`, which holds the IaC definition that flows unchanged into `uat` and then `exp`. Note that `dev` is *not* a free sandbox — it is part of the production tenant and subject to the same security guardrails (validated services + Azure Policy). Unconstrained experimentation belongs in the separate **POC tenant**.

---

## dev — Development (Governed dev workspace)

**Role:** A governed development workspace in the **production tenant** where application teams develop and iterate on their applications — using **only security-assessed, validated Azure services**, on disposable infrastructure. Convenient and self-service via the portal, yet fully inside the organization's guardrails. It is **not** a free-for-all sandbox.

**Who deploys & how:** Application teams deploy resources **directly through the Azure Portal** (click-ops). No IaC requirement here — but every action is constrained by **Azure Policy**, which blocks forbidden configurations (non-validated services, disallowed regions/SKUs, insecure settings, missing tags, etc.).

**Key principle:** Anything in `dev` is disposable and **not promoted** — if you want it to live on, you must (re)build it as IaC in `sim`. Only services already **assessed and approved by security** are available; if a service is blocked, that's by design.

**Typical use cases**
- Building and iterating on application components using approved Azure services.
- Validating a design with real (but throwaway) resources before formalizing it as IaC for `sim`.
- Reproducing a support issue interactively within the governed environment.
- Confirming a workload pattern is feasible **within policy** before investing in IaC.

**Do**
- ✅ Develop and iterate via the portal using validated services.
- ✅ Tear down resources you no longer need (cost hygiene).
- ✅ Use findings here to inform the IaC you write for `sim`.
- ✅ Request a security assessment if you need a service that isn't yet validated.

**Don't**
- ❌ Treat `dev` resources as permanent or relied-upon by anyone.
- ❌ Use real/production data.
- ❌ Expect a portal-built resource to "move forward" — it won't.
- ❌ Use `dev` for unconstrained experimentation, unvalidated services, or throwaway POCs — **use the dedicated POC tenant** for that.

---

## sim — Simulation (IaC source-of-truth)

**Role:** A **production-like simulation** environment that is also the **single source-of-truth for Infrastructure as Code**. What you prove out manually in `dev`, you formalize as code here. This is where the delivery pipeline begins.

**Who deploys & how:** Application teams deploy **exclusively via IaC** (e.g. Bicep / Terraform through CI/CD). Portal click-ops is not permitted — the environment must always be reproducible from code.

**Key principle:** The IaC committed for `sim` is the exact definition that gets promoted to `uat` and `exp`. If it isn't in code, it doesn't exist.

**Typical use cases**
- Authoring and validating the IaC that defines a workload's infrastructure.
- Integration testing across components deployed together.
- Simulating production-like scenarios: configuration, networking, scaling behavior, data flows.
- Catching drift and reproducibility issues early — before OPS takes over.

**Do**
- ✅ Define **all** infrastructure as code and deploy through the pipeline.
- ✅ Keep `sim` reproducible end-to-end from a clean state.
- ✅ Parameterize so the same code can target `uat` and `exp`.

**Don't**
- ❌ Make manual portal changes (this breaks the source-of-truth guarantee).
- ❌ Hardcode environment-specific values that won't promote cleanly.

---

## uat — User Acceptance / Pre-production

**Role:** The pre-production environment where the workload is validated and accepted before going live. From this point on, the **OPS team owns deployment**.

**Who deploys & how:** The **OPS team** deploys, using the **IaC defined in `sim`** — promoted, not rewritten. Application teams hand over; OPS operates.

**Key principle:** `uat` proves that the `sim`-defined IaC deploys and behaves correctly under OPS-controlled, production-like conditions. No new infrastructure is invented here.

**Typical use cases**
- User Acceptance Testing (UAT) and sign-off by business/QA stakeholders.
- Final integration, performance, and security validation in a prod-like setup.
- Rehearsing the OPS deployment/runbook before the production rollout.
- Validating release candidates ahead of an `exp` deployment.

**Do**
- ✅ Promote the *same* IaC artifacts that were validated in `sim`.
- ✅ Use this environment for formal acceptance and OPS rehearsal.
- ✅ Treat it as a gate: nothing reaches `exp` without passing `uat`.

**Don't**
- ❌ Apply ad-hoc fixes here — fix in `sim` and re-promote.
- ❌ Let application teams deploy directly (OPS owns it from `uat` onward).

---

## exp — Exploitation / Production

**Role:** The **production** environment serving real users and live traffic. Highest level of control, stability, and change governance.

**Who deploys & how:** The **OPS team** deploys, promoting the IaC that was validated through `sim` and accepted in `uat`.

**Key principle:** Production runs exactly what was accepted in `uat`. Changes follow the full pipeline — `sim → uat → exp` — with appropriate change control.

**Typical use cases**
- Running the live, customer-facing workload.
- Controlled, scheduled releases via the OPS-owned promotion process.
- Production monitoring, alerting, incident response, and operations.

**Do**
- ✅ Deploy only through the governed promotion pipeline.
- ✅ Keep production in lockstep with what was validated upstream.
- ✅ Route any fix back through `sim → uat` first.

**Don't**
- ❌ Make manual or out-of-band changes.
- ❌ Introduce anything that hasn't passed `uat`.

---

## Responsibilities at a glance

| Activity | dev | sim | uat | exp |
|----------|:---:|:---:|:---:|:---:|
| Owner | App team | App team | OPS team | OPS team |
| Deployment method | Portal | IaC | IaC (promoted) | IaC (promoted) |
| Source of IaC truth | — | ✅ | inherits sim | inherits sim |
| Part of promotion pipeline | ❌ | ✅ | ✅ | ✅ |
| Manual changes allowed | ✅ (within policy) | ❌ | ❌ | ❌ |
| Real users / live traffic | ❌ | ❌ | ❌ | ✅ |

---

## Access & RBAC

> Access and role assignments across these environments are owned and managed by the **IAM team**. Refer to their documentation / request process for the specific roles granted in each environment.

---

## Quick decision guide

- **"I want to trial an unvalidated service / build a throwaway POC."** → **POC tenant** (separate tenant).
- **"I want to develop with approved services via the portal."** → `dev` (governed, validated services only).
- **"I'm ready to define my infrastructure properly."** → write IaC for `sim`.
- **"It works in sim, we need acceptance/sign-off."** → OPS promotes to `uat`.
- **"It's accepted, ship it."** → OPS promotes to `exp`.
