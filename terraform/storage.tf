###############################################################################
# S3 buckets for Loki (log chunks + index) and Tempo (trace blocks): private, encrypted, TLS only, auto-expiring
###############################################################################
resource "aws_s3_bucket" "store" {
  for_each      = local.s3 ? toset(["loki", "tempo"]) : toset([])
  bucket_prefix = "${local.name}-${each.key}-"
  force_destroy = var.s3_force_destroy
}

resource "aws_s3_bucket_public_access_block" "store" {
  for_each                = aws_s3_bucket.store
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "store" {
  for_each = aws_s3_bucket.store
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "store" {
  for_each = aws_s3_bucket.store
  bucket   = each.value.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

data "aws_iam_policy_document" "tls_only" {
  for_each = aws_s3_bucket.store
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = [each.value.arn, "${each.value.arn}/*"]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "store" {
  for_each   = aws_s3_bucket.store
  bucket     = each.value.id
  policy     = data.aws_iam_policy_document.tls_only[each.key].json
  depends_on = [aws_s3_bucket_public_access_block.store]
}

# Loki and Tempo delete expired data themselves; this rule is a cost backstop (retention + a few days)
resource "aws_s3_bucket_lifecycle_configuration" "store" {
  for_each = aws_s3_bucket.store
  bucket   = each.value.id
  rule {
    id     = "expire"
    status = "Enabled"
    filter {}
    expiration {
      days = each.key == "loki" ? var.loki_retention_days + 3 : ceil(var.tempo_retention_hours / 24) + 3
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}
