# Gold Tier — Delivery Standards

## What Is Gold

Gold builds on Silver. It adds backup, recovery, and extended monitoring to a module that already meets the security baseline and high availability requirements.

A Gold module protects data. Teams can recover from data loss, accidental deletion, or corruption within a defined recovery window.

---

## Goal

Protect data against loss and give teams the visibility to know when backup health is at risk.

---

## Prerequisites

- The Silver module is complete, published, and used by at least one team
- All Silver delivery standards are met
- No open findings from any previous security review

---

## Deliverables

A Gold module ships with:

- An updated Terraform module with backup configuration
- Backup health alerts and extended monitoring rules
- An updated user guide
- Updated Terraform usage examples
- A Silver → Gold upgrade guide

**Monitoring:** Backup health metrics and alerts, on top of Silver baseline monitoring.

**Backup:** Backup enabled with configurable retention and tested recovery.

---

## Delivery Standards

A Gold module is considered done when all of the following are true:

- All CI pipeline steps pass with no errors (see Module Development Guide)
- Checkov reports no critical or high findings
- All Silver delivery standards are still met

### Backup

- Backup is enabled by default and configurable via a variable
- Retention period is exposed as a variable with a minimum enforced value — it must not be set below the company minimum retention policy (see: *Data Retention Policy*, internal reference)
- Backup data is isolated from the protected resource — the exact topology (vault, resource group, subscription) is defined by the service assessment
- Soft delete is enabled where the service supports it — it must not be disabled
- Recovery steps are documented and have been tested — a restore must complete successfully before the module is published
- Point-in-time restore must be enabled where the service supports it

### Extended Monitoring

The following are added on top of the Silver baseline monitoring.

#### Backup Health Alerts

- An alert fires when a backup job fails
- An alert fires when no successful backup has completed within the expected window (RPO breach)
- An alert fires when the recovery point age exceeds the defined threshold
- All alert thresholds are configurable via variables
- Alert rules reference the same shared action group variable used at Silver
- Alert severities follow the company alerting standard — see: *Alerting Severity Levels* (internal reference)

#### Backup Metrics

- Backup job success rate is tracked via a log query in the Log Analytics workspace
- Last successful backup time is tracked via a log query in the Log Analytics workspace

### Silver → Gold Upgrade Guide

The upgrade guide is a required deliverable. It must cover:

- What changed between Silver and Gold (new variables, new resources, changed defaults)
- Which variables are new and whether they are required or optional
- Step-by-step instructions to apply Gold without destroying existing resources
- Any state changes that require a `terraform state mv` or import before applying
- A note on whether the upgrade causes downtime and how to minimise it
- Instructions for validating that backup is working after the upgrade

### Forbidden Configurations

The baseline forbidden configurations are defined in the Module Development Guide. The service assessment defines any additional ones for the specific service.

---

## Use Cases

Gold is the right tier for:

- Business-critical applications that store data which must be recoverable
- Production workloads subject to data retention or compliance requirements
- Services where data loss would have a significant business or regulatory impact

It is not suitable for workloads that require multi-region resilience. Use Platinum for those.

---

## Ready for Platinum

A Gold module is ready to move to Platinum when:

- The module is published and used by at least one team
- A restore has been completed successfully in a non-production environment
- All backup health alerts are active and have been tested by triggering a condition or using Azure Monitor test alerts
- All CI pipeline steps pass with no errors
- Checkov reports no critical or high findings

---

## Related Pages

- Module Development Lifecycle *(TICKET-02)*
- Module Development Guide
- Silver Tier Delivery Standards *(TICKET-04)*
- Platinum Tier Delivery Standards *(TICKET-06)*
