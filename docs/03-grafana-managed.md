# 3. Grafana: Amazon Managed Grafana (`grafana_mode = "managed"`)

The usual enterprise setup on AWS. AWS runs, patches, scales and backs up Grafana. Users sign in with SSO, and
access is per user role (Admin, Editor, Viewer).

## What gets created (`grafana_managed.tf`)

| Resource | Purpose |
|---|---|
| `aws_grafana_workspace` | Grafana 12.4, SSO (`AWS_SSO`), customer-managed permissions, unified alerting |
| IAM role `<cluster>-grafana-workspace` | Read-only AMP permissions (query, series, rules, alerts) |
| VPC connection (`vpc_configuration`) | Workspace network interfaces in the cluster's private subnets, plus a security group with outbound access only |
| `aws_grafana_role_association` | Your Identity Center users get **ADMIN** |
| Service account + token | Lets Terraform's `grafana` provider manage content (expires after 30 days; the next apply renews it) |
| Data sources | **Amazon Managed Prometheus** (uid `amp`, plugin `grafana-amazonprometheus-datasource`, *Workspace IAM role*), **Loki** (uid `loki`), **Tempo** (uid `tempo`) |
| Folder + dashboards | **EKS Foundations**: *Overview* and *best-bags: metrics, logs and traces* |

### Why a VPC connection and internal NLBs

Loki and Tempo run inside the cluster. Amazon Managed Grafana runs outside your VPC. To reach them without exposing
them to the internet:

1. The chart creates the Services `loki-gateway` (3100) and `tempo-gateway` (3200) as **internal** Network Load
   Balancers (`aws-load-balancer-internal: "true"`). The built-in AWS cloud provider creates them, so no extra
   controller is needed. `loadBalancerSourceRanges` limits access to the VPC CIDR.
2. The workspace gets network interfaces in the private subnets, so it can reach those internal NLBs.
3. AMP calls from the workspace go out through the NAT gateway. If you have no NAT, add an `aps-workspaces`
   interface VPC endpoint.

## Deploy

```hcl
# terraform.tfvars
grafana_mode            = "managed"
grafana_admin_usernames = ["jane.doe"]     # IAM Identity Center user name(s)
```

```bash
terraform apply
terraform output -raw grafana_url        # https://g-xxxxxxxxxx.grafana-workspace.<region>.amazonaws.com
```

Open the URL and sign in with your Identity Center user, then go to **Dashboards > EKS Foundations**.

## Verify

- **Connections > Data sources**: click **Save & test** on *Amazon Managed Prometheus*, *Loki* and *Tempo*. All
  three should succeed.
- **Explore > Amazon Managed Prometheus**: `sum(rate(nginx_http_requests_total[1m]))`
- **Alerting > Alert rules**: the `eks-foundations.*` groups appear as *data source-managed* rules from AMP.

## Add more users

Add them to `grafana_admin_usernames` and apply again. You can also use the console: **Amazon Managed Grafana >
workspace > Authentication > Assign new user or group**, with role Viewer, Editor or Admin. In an enterprise, assign
Identity Center **groups** instead of individual users.
