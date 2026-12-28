# 1. Prerequisites

## An EKS cluster

Any EKS cluster works if it meets these conditions:

- **Authentication mode `API` or `API_AND_CONFIG_MAP`.** Terraform and Helm use your IAM identity through an access
  entry. The identity that created the cluster has cluster-admin by default.
- **Nodes in private subnets with outbound internet.** Each pod pulls its image from Docker Hub or quay.io, and
  best-bags runs `npm install`. A NAT gateway provides this; the course's `enable_outbound_internet_access = true`
  creates one.
- **Private subnets tagged `kubernetes.io/role/internal-elb = 1`.** Managed mode needs this tag to place the
  internal NLBs for Loki and Tempo. The course VPC already sets it.

The [EKS Foundations](https://github.com/lm-academy/eks-foundations-starter) course cluster meets all three once you
finish its labs: the VPC, IAM roles, control plane, add-ons, node group and CoreDNS.

### Node size

This stack adds about 12 pods: 2 per node (node-exporter and the OpenTelemetry Collector) plus about 8 single pods.
Small instance types limit the number of pods per node (`t3.small` allows 11, `t3.medium` allows 17). In the
course project, set the following in `infra/terraform.tfvars`, then run `terraform apply` in `infra/`:

```hcl
node_group_instance_types   = ["t3.medium", "t3a.medium"]
node_group_desired_capacity = 2
node_group_maximum_capacity = 3
```

## Tools

| Tool | Version | Used for |
|---|---|---|
| Terraform | 1.10 – 1.15 | everything (`terraform/`) |
| AWS CLI v2 | 2.x | credentials, `aws eks get-token` (used by the Helm provider) |
| kubectl | matching the cluster | checks, port-forward |

The course devcontainer already has all three. Helm is **not** needed: Terraform's Helm provider installs the
charts.

## AWS access and state

```bash
export AWS_REGION=us-east-1                         # the cluster's region
aws sts get-caller-identity                         # the identity that will run Terraform
aws eks update-kubeconfig --name eks-foundations    # kubectl reaches the cluster
kubectl get nodes                                   # nodes Ready
```

Terraform state goes to an S3 bucket you own. The course's state bucket works: this project uses a different key
(`eks-observability/terraform.tfstate`).

## IAM Identity Center (managed mode only)

Amazon Managed Grafana signs users in through **IAM Identity Center**. Set it up once per account or organization:

1. Console: **IAM Identity Center > Enable**. Use the same region as the cluster if you can.
2. **Users > Add user**, for example `jane.doe`. Confirm the e-mail invitation and set a password and MFA.
3. Put the user name in `terraform.tfvars`: `grafana_admin_usernames = ["jane.doe"]`.

If you skip this, `terraform apply` stops with a clear message. Use `grafana_mode = "self-managed"` instead.

## Permissions

The identity running Terraform needs to create AMP, Grafana, IAM roles, EKS add-ons and Pod Identity
associations, S3 buckets, security groups, and read Identity Center (`sso:ListInstances`,
`identitystore:GetUserId`). An administrator role covers all of this in a lab account.
