# Silver Tier — Delivery Standards

## What Is Silver

Silver builds on Bronze. It adds high availability and baseline monitoring to a module that already meets the security baseline.

A Silver module can sustain a single failure — a zone, an instance, or a component — without losing service. It also gives teams enough visibility to know when something is wrong.

---

## Goal

Make the service resilient to single failures within a region, and give teams a baseline level of observability.

---

## Prerequisites

- The Bronze module is complete, published, and used by at least one team
- No open findings from any previous security review

---

## Deliverables

A Silver module ships with:

- An updated Terraform module with high availability options
- Baseline diagnostic settings and alert rules
- An updated user guide
- Updated Terraform usage examples
- A Bronze → Silver upgrade guide

**Monitoring:** Diagnostic settings and baseline alerts.

**Backup:** None at this stage.

---

## Delivery Standards

A Silver module is considered done when all of the following are true:

- All CI pipeline steps pass with no errors (see Module Development Guide)
- Checkov reports no critical or high findings
- All Bronze delivery standards are still met

### High Availability

- Zone redundancy is supported and configurable via a variable — it must not be hardcoded
- The module supports at least two instances or replicas when zone redundancy is enabled
- No single point of failure exists in the data plane within a single region when HA is enabled
- HA can be disabled for non-production environments without breaking the module
- Service-specific HA patterns (replication, clustering, active-active) are defined by the service assessment

### Monitoring

#### Diagnostic Settings

- Logs and metrics are exported to a Log Analytics workspace
- The workspace resource ID is passed as a variable — not hardcoded
- The categories to collect (audit logs, operational logs, metrics) are defined by the service assessment
- Diagnostic settings must be enabled by default and configurable

#### Baseline Alerts

- At least one availability or health alert is defined for the resource
- At least one key performance metric alert is defined (service-specific, defined by the assessment)
- All alert rules are configurable — thresholds and enablement must be exposed as variables
- Alert rules reference a shared action group passed as a variable — no hardcoded notification targets
- Alert severities follow the company alerting standard — see: *Alerting Severity Levels* (internal reference)

### Bronze → Silver Upgrade Guide

The upgrade guide is a required deliverable. It must cover:

- What changed between Bronze and Silver (new variables, new resources, changed defaults)
- Which variables are new and whether they are required or optional
- Step-by-step instructions to apply Silver without destroying existing resources
- Any state changes that require a `terraform state mv` or import before applying
- A note on whether the upgrade causes downtime and how to minimise it
- Instructions for validating that monitoring and alerts are working after the upgrade

### Forbidden Configurations

The baseline forbidden configurations are defined in the Module Development Guide. The service assessment defines any additional ones for the specific service.

---

## Use Cases

Silver is the right tier for:

- Production workloads that need availability but do not store critical data
- Applications where downtime is costly but data loss is acceptable
- Services that need basic observability in production

It is not suitable for workloads that require data protection or recovery guarantees. Use Gold for those.

---

## Ready for Gold

A Silver module is ready to move to Gold when:

- The module is published and used by at least one team
- High availability has been tested — at least one zone failure was simulated or a failover was triggered and the service remained available
- All baseline alerts are active and have been tested by triggering a condition or using Azure Monitor test alerts
- All CI pipeline steps pass with no errors
- Checkov reports no critical or high findings

---

## Related Pages

- Module Development Lifecycle *(TICKET-02)*
- Module Development Guide
- Bronze Tier Delivery Standards *(TICKET-03)*
- Gold Tier Delivery Standards *(TICKET-05)*
