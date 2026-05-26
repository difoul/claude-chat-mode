# Terraform Module Development Guide

## Purpose

This guide defines the technical standards for building Azure Terraform modules. All modules must follow these standards regardless of tier.

---

## Before You Start

A module cannot be built until the security team has completed the service assessment. That review produces two things:

- Usage guidelines for the service
- A custom Azure role with the right permissions

Do not begin Terraform work until both are available.

> See: *Service Assessment Request Process (TICKET-01)*

---

## Module Structure

Every module must follow this file structure:

```
terraform-azure-<service>/
├── main.tf                    # Core resource definitions
├── variables.tf               # All input variable declarations
├── outputs.tf                 # All output declarations
├── versions.tf                # Terraform and provider version constraints
├── .terraform.lock.hcl        # Provider version and checksum pins
└── README.md                  # User guide (kept up to date at each tier)
```

Sub-modules go under a `modules/` directory if the module is split into components.

---

## Naming

- Module repository name: `terraform-azure-<service>` (lowercase, hyphens only)
- Resource names: follow the company naming convention — `<type>-<app>-<env>-<index>`
- Variable and output names: snake_case

---

## Versioning

- Use semantic versioning: `MAJOR.MINOR.PATCH`
- Tag every release in source control
- Breaking changes increment the MAJOR version
- Pin provider versions using `~>` to allow patch updates only
- Commit the `.terraform.lock.hcl` file — it pins provider checksums and ensures reproducible builds

---

## Variables

Every module must expose these variables as a minimum:

| Variable | Type | Description | Required |
|---|---|---|---|
| `resource_group_name` | `string` | Resource group where the resource will be created | Yes |
| `location` | `string` | Azure region | Yes |
| `name` | `string` | Name of the resource | Yes |
| `environment` | `string` | Environment label (`dev`, `staging`, `prod`) | Yes |
| `tags` | `map(string)` | Tags applied to all resources in the module | Yes |

In addition to these, every module must expose the four standard security interfaces:

| Interface | Variable name | Purpose |
|---|---|---|
| Private networking | `networking` | Controls private network access to the resource — enforced, not optional |
| Managed identity | `managed_identity` | Enables system or user-assigned identity — avoids credential passing |
| Encryption | `encryption` | Controls encryption configuration including customer-managed keys |
| Resource lock | `lock` | Prevents accidental deletion or modification of the resource |

Service-specific variables are added on top of these. They come from the service assessment.

Rules:
- Every variable must have a `description` and a `type`
- Use `validation` blocks to catch invalid input early
- Do not hardcode environment-specific values (regions, names, IDs)
- Variables that accept secrets or credentials must be declared with `sensitive = true`

---

## Outputs

- Every output must have a `description`
- Always expose the resource ID as an output
- Expose any attribute that a downstream module or resource is likely to need
- Outputs that return sensitive values must be declared with `sensitive = true`

---

## Forbidden Configurations

These must be blocked inside every module — either hardcoded or enforced through variable validation:

| Configuration | Reason |
|---|---|
| Public network access enabled | All services must use private networking by default |
| Soft delete disabled (where supported) | Prevents accidental permanent data loss |
| TLS below the minimum approved version | Enforced encryption standard |

The service assessment defines any additional forbidden configurations for a given service.

---

## Code Quality

- All resources must include the `tags` variable
- Avoid `count` for conditional resources — use `for_each` with a map instead
- Do not use `depends_on` unless there is no other way to express the dependency

---

## CI Pipeline

Every module must pass the following steps in CI before it can be published or promoted to the next tier.

| Step | Tool | What It Checks |
|---|---|---|
| Format | `terraform fmt -check` | Code is correctly formatted |
| Validation | `terraform validate` | Configuration is syntactically valid |
| Linting | `tflint` | Best practice violations and provider-specific rules |
| Security scanning | `checkov` | Misconfigurations and policy violations |
| Documentation | `terraform-docs` | README is up to date with current variables and outputs |

All steps must pass with no errors. A failed step blocks publish.

---

## Related Pages

- Service Assessment Request Process *(TICKET-01)*
- Module Development Lifecycle *(TICKET-02)*
