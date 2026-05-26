# Terraform Module Development Lifecycle

## Overview

This page explains how Azure Terraform modules are built and improved over time. Modules go through four stages — **Bronze, Silver, Gold, and Platinum** — each one adding more features on top of the last.

Before any module work starts, the Azure service must first go through a security review. See: *Service Assessment Request Process*.

---

## Before We Start

> A module can only be built once the security team has reviewed and approved the service. This review produces two things:
> - Guidelines on how the service can be used
> - A custom Azure role with the right permissions for that service

---

## The Four Stages

| Stage | Focus | Monitoring | Backup |
|---|---|---|---|
| **Bronze** | Basic working module — security requirements met | None | None |
| **Silver** | High availability | Basic alerts and diagnostics | None |
| **Gold** | Backup and recovery | Backup health alerts | Yes |
| **Platinum** | Multi-region deployment | Full monitoring and dashboards | Carries over from Gold |

Each stage builds on the previous one. Teams can move from Bronze to Silver (or higher) without starting over.

---

## Stage Details

### Bronze — Basic Module

**Goal:** Get a working, secure module out as quickly as possible.

**To start this stage:**
- Security review is done and approved
- Custom Azure role is defined

**What gets delivered:**
- A Terraform module that meets all security requirements
- Required settings enforced; unsafe configurations blocked
- User guide (first version)
- Usage examples

**Monitoring:** None at this stage.

**Backup:** None at this stage.

**Use cases:**
- Development and test environments
- Proof of concept and prototypes
- Internal tools with low business impact
- Non-production workloads

**Ready for Silver when:**
- Module is published and used by at least one team
- No open security issues

---

### Silver — High Availability + Basic Monitoring

**Goal:** Make the service keep running if one part fails, and add basic visibility.

**To start this stage:**
- Bronze is complete and published

**What gets delivered:**
- Options for high availability (zone redundancy, replication, etc.)
- Updated user guide
- Usage examples
- Guide for upgrading from Bronze to Silver

**Monitoring:** Basic alerts and diagnostic settings.

**Backup:** None at this stage.

**Use cases:**
- Production workloads that need availability but do not store critical data
- Applications where some downtime is costly but data loss is acceptable
- Medium-criticality services that need basic observability

**Ready for Gold when:**
- High availability options are tested
- Basic alerts are working in the target environment

---

### Gold — Backup & Recovery + More Monitoring

**Goal:** Protect data and keep a closer eye on backup health.

**To start this stage:**
- Silver is complete and published

**What gets delivered:**
- Updated user guide
- Usage examples
- Guide for upgrading from Silver to Gold

**Monitoring:** Backup health metrics and alerts added on top of Silver.

**Backup:** Backup setup with clear retention rules and tested recovery steps.

**Use cases:**
- Business-critical applications that store data which must be recoverable
- Production workloads subject to data retention or compliance requirements
- Services where data loss would have a significant business or regulatory impact

**Ready for Platinum when:**
- Backup and restore have been tested
- All new alerts are active

---

### Platinum — Multi-region + Full Monitoring

**Goal:** Support deployments across regions with complete visibility.

**To start this stage:**
- Gold is complete and published

**What gets delivered:**
- Multi-region setup support
- Failover configuration and requirements
- Updated user guide
- Usage examples
- Guide for upgrading from Gold to Platinum

**Monitoring:** Cross-region dashboards and distributed alerts added on top of Gold.

**Backup:** No changes — Gold backup configuration carries over.

**Use cases:**
- Mission-critical applications that cannot tolerate regional outages
- Services with strict RPO and RTO requirements
- Global applications serving users across multiple regions
- Workloads subject to high-availability compliance obligations

**Done when:**
- Failover across regions has been tested
- Cross-region dashboards are live

---

## What Gets Delivered at Each Stage

| Deliverable | Bronze | Silver | Gold | Platinum |
|---|:---:|:---:|:---:|:---:|
| Terraform module | ✓ | ✓ | ✓ | ✓ |
| User guide | Created | Updated | Updated | Updated |
| Usage examples | ✓ | ✓ | ✓ | ✓ |
| Upgrade guide | — | ✓ | ✓ | ✓ |
| Monitoring | — | Basic | Extended | Full |
| Backup | — | — | ✓ | ✓ |

---

## Who Does What

| Team | Role |
|---|---|
| Security team | Runs the service review and defines the custom Azure role |
| Platform team | Builds the module and moves it through each stage |
| Application teams | Use the modules and request upgrades when needed |

---

## Related Pages

- Service Assessment Request Process *(TICKET-01)*
- Bronze Tier Delivery Standards *(TICKET-03)*
- Silver Tier Delivery Standards *(TICKET-04)*
- Gold Tier Delivery Standards *(TICKET-05)*
- Platinum Tier Delivery Standards *(TICKET-06)*
