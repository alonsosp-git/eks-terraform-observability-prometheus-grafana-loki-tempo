terraform {
  # Remote state in S3 (partial configuration: pass the bucket at init time).
  #   terraform init -backend-config="bucket=YOUR_STATE_BUCKET"
  # Same bucket as the EKS Foundations infra/ project is fine - the key is different.
  backend "s3" {
    key          = "eks-observability/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
