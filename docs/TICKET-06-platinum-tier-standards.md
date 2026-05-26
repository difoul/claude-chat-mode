# Platinum Tier — Delivery Standards

## What Is Platinum

Platinum builds on Gold. It adds multi-region deployment support and full cross-region observability to a module that already meets the security baseline, high availability, and backup requirements.

A Platinum module can sustain a full regional outage. Traffic fails over to a secondary region automatically or on demand, within defined recovery time objectives.

---

## Goal

Support deployments across multiple Azure regions with complete visibility across all regions from a single place.

---

## Prerequisites

- The Gold module is complete, published, and used by at least one team
- All Gold delivery standards are met
- No open findings from any previous security review

---

## Deliverables

A Platinum module ships with:

- An updated Terraform module with multi-region deployment support
- Failover configuration and requirements
- Cross-region dashboards and distributed alert rules
- An updated user guide
- Updated Terraform usage examples
- A Gold → Platinum upgrade guide

**Monitoring:** Cross-region dashboards and distributed alerts, on top of Gold monitoring.

**Backup:** No changes — Gold backup configuration carries over.

---

## Delivery Standards

A Platinum module is considered done when all of the following are true:

- All CI pipeline steps pass with no errors (see Module Development Guide)
- Checkov reports no critical or high findings
- All Gold delivery standards are still met

### Multi-Region

- Primary and secondary regions are configurable via variables — no region is hardcoded
- The module supports the topologies available for the service, as defined by the service assessment — the topology is configurable via a variable
- Failover mode is configurable: automatic or manual
- The secondary region is fully provisioned by the module — it must not require manual steps
- Data replication between regions is enabled — the target region and replication mode are exposed as variables
- RPO and RTO targets are documented in the module README — values are defined by the service assessment
- Service-specific multi-region patterns are defined by the service assessment

### Traffic Routing

Where required by the service assessment:

- The module includes or integrates with a traffic routing layer (Azure Front Door, Traffic Manager, or equivalent)
- The routing layer is configurable via variables — health probe paths, failover thresholds, and routing method must be exposed
- DNS failover is handled by the routing layer — no manual DNS changes should be required during a failover

### Full Monitoring

All monitoring from Silver and Gold carries over, including diagnostic settings. Diagnostic settings must be deployed in both the primary and secondary regions.

The following are added on top.

#### Cross-Region Dashboards

- A single Azure Monitor workbook covers both primary and secondary regions
- The workbook includes availability, performance, and backup health metrics for each region
- The module must output all data needed to populate the workbook — how workbooks are deployed follows the organisation's shared monitoring standard

#### Distributed Alerts

- All alert rules from Silver and Gold are replicated to the secondary region
- An alert fires when the primary region becomes unavailable
- An alert fires when failover is triggered — whether automatic or manual
- All alert rules reference the shared action group variable
- Alert severities follow the company alerting standard — see: *Alerting Severity Levels* (internal reference)

### Gold → Platinum Upgrade Guide

The upgrade guide is a required deliverable. It must cover:

- What changed between Gold and Platinum (new variables, new resources, changed defaults)
- Which variables are new and whether they are required or optional
- Step-by-step instructions to apply Platinum without destroying existing resources
- Any state changes that require a `terraform state mv` or import before applying
- A note on whether the upgrade causes downtime and how to minimise it
- Instructions for validating that failover works after the upgrade

### Forbidden Configurations

The baseline forbidden configurations are defined in the Module Development Guide. The service assessment defines any additional ones for the specific service.

---

## Use Cases

Platinum is the right tier for:

- Mission-critical applications that cannot tolerate a full regional outage
- Services with strict RPO and RTO requirements
- Global applications serving users across multiple regions
- Workloads subject to high-availability compliance obligations

---

## Done

Platinum is the final tier. There is no higher tier to promote to.

A Platinum module is considered complete when:

- The module is published and used by at least one team
- A regional failover has been tested end to end — traffic must route to the secondary region and the service must remain available
- Cross-region dashboards are live and cover both regions — the module outputs have been validated and the workbook has been deployed following the organisation's shared monitoring standard
- All distributed alert rules are active in both regions
- All CI pipeline steps pass with no errors
- Checkov reports no critical or high findings

---

## Related Pages

- Module Development Lifecycle *(TICKET-02)*
- Module Development Guide
- Gold Tier Delivery Standards *(TICKET-05)*
