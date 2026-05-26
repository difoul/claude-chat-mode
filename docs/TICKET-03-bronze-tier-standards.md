# Bronze Tier — Delivery Standards

## What Is Bronze

Bronze is the first version of a module. It covers the security baseline defined by the security team's assessment. No other features are expected at this stage.

---

## Goal

Get a working, secure module out as quickly as possible. The module must pass the security baseline before it is published.

---

## Prerequisites

The security team's service assessment must be complete before any Terraform work begins.

> See: *Service Assessment Request Process (TICKET-01)*

---

## Deliverables

A Bronze module ships with:

- A Terraform module that meets all security requirements from the assessment
- A user guide (first version)
- Terraform usage examples

**Monitoring:** None at this stage.

**Backup:** None at this stage.

---

## Delivery Standards

A Bronze module is considered done when all of the following are true:

- All CI pipeline steps pass with no errors (see Module Development Guide)
- Checkov reports no critical or high findings

### Security Controls

- All controls from the security team's service assessment are implemented
- The custom Azure role is documented and linked in the module README
- Public network access is disabled by default
- Encryption is enabled using platform-managed keys as a minimum
- No secrets or credentials are accepted as plain-text inputs — Key Vault references or managed identities must be used instead

### Standard Security Interfaces

Every module must expose these standard interfaces. They implement the security controls above in a consistent way across all modules.

| Interface | Variable name | Purpose |
|---|---|---|
| Private networking | `networking` | Controls private network access to the resource — enforced, not optional |
| Managed identity | `managed_identity` | Enables system or user-assigned identity — avoids credential passing |
| Encryption | `encryption` | Controls encryption configuration including customer-managed keys |
| Resource lock | `lock` | Prevents accidental deletion or modification of the resource |

All four must be present. The service assessment defines which are required versus optional for a given service. Detailed variable definitions are in the Module Development Guide.

### Forbidden Configurations

The baseline forbidden configurations are defined in the Module Development Guide. The service assessment defines any additional ones for the specific service.

---

## Use Cases

Bronze is the right tier for:

- Development and test environments
- Proof of concept and prototypes
- Internal tools with low business impact
- Non-production workloads

It is not suitable for production workloads that require availability guarantees, data protection, or compliance with recovery objectives.

---

## Ready for Silver

A Bronze module is ready to move to Silver when:

- The module is published and used by at least one team
- All CI pipeline steps pass with no errors
- Checkov reports no critical or high findings
- No open findings from the security team's assessment

---

## Related Pages

- Service Assessment Request Process *(TICKET-01)*
- Module Development Lifecycle *(TICKET-02)*
- Module Development Guide
- Silver Tier Delivery Standards *(TICKET-04)*
