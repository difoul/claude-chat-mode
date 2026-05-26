# Bronze Tier — User Guide

## What Is Bronze

Bronze is the first version of a module. It gives you the minimum you need to deploy a service safely.

The focus is security. The module meets all requirements from the security team's assessment. Unsafe configurations are blocked inside the module — you do not need to configure them yourself.

> **Before you start:** Make sure your team has the custom Azure role for this service. If not, contact the platform team.

---

## What You Get

| Feature | Available at Bronze |
|---|---|
| Secure deployment with safe defaults | Yes |
| Required settings enforced | Yes |
| High availability | No — available at Silver |
| Monitoring and alerts | No — available at Silver |
| Backup | No — available at Gold |
| Multi-region | No — available at Platinum |

**Monitoring:** None at this stage.

**Backup:** None at this stage.

---

## How to Deploy

1. Copy the usage example below into your Terraform configuration.
2. Fill in the required variables for your environment.
3. Run `terraform plan` to review what will be created.
4. Run `terraform apply` to deploy.

> **Note:** Do not try to override the security settings inside the module. Those are enforced by the platform team and are not optional.

---

## Required Variables

| Variable | Type | Description |
|---|---|---|
| `resource_group_name` | `string` | Resource group where the resource will be created |
| `location` | `string` | Azure region |
| `name` | `string` | Name of the resource |
| `environment` | `string` | Environment label (e.g. `dev`, `staging`, `prod`) |
| `tags` | `map(string)` | Tags to apply to all resources |

Service-specific variables are listed in the module's README.

---

## Terraform Usage Examples

### Minimum Required Configuration

```hcl
module "<service>_example" {
  source = "git::https://<your-registry>/terraform-azure-<service>?ref=v1.0.0"

  resource_group_name = "rg-myapp-dev"
  location            = "westeurope"
  name                = "<service>-myapp-dev-001"
  environment         = "dev"

  tags = {
    team        = "myapp"
    environment = "dev"
    cost_center = "cc-1234"
  }
}
```

> Replace `<service>` and `<your-registry>` with the values provided by the platform team when the module is published.

### Referencing Module Outputs

```hcl
output "resource_id" {
  value = module.<service>_example.id
}
```

Available outputs are listed in the module's README.

---

## Ready to Upgrade?

When you need high availability or monitoring, ask the platform team to upgrade the module to Silver.

You do not need to redeploy from scratch — Silver builds on top of Bronze.

---

## Related Pages

- Service Assessment Request Process *(TICKET-01)*
- Module Development Lifecycle *(TICKET-02)*
- Silver Tier User Guide *(TICKET-04)*
