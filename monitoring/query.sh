#!/usr/bin/env bash
# Runs a PromQL query against the Amazon Managed Service for Prometheus workspace (SigV4 with your AWS credentials,
# curl --aws-sigv4: nothing to install).
#   bash monitoring/query.sh 'up'
#   bash monitoring/query.sh 'sum(rate(nginx_http_requests_total[1m]))'
set -euo pipefail
Q="${1:-up}"
cd "$(dirname "$0")/../terraform"
URL="$(terraform output -raw amp_query_url)"
REGION="${AWS_REGION:-us-east-1}"
eval "$(aws configure export-credentials --format env)"
ARGS=(--silent --show-error --aws-sigv4 "aws:amz:${REGION}:aps" --user "${AWS_ACCESS_KEY_ID}:${AWS_SECRET_ACCESS_KEY}")
[ -n "${AWS_SESSION_TOKEN:-}" ] && ARGS+=(-H "x-amz-security-token: ${AWS_SESSION_TOKEN}")
R=$(curl "${ARGS[@]}" "$URL" --data-urlencode "query=${Q}")
echo "$R" | python3 -m json.tool 2>/dev/null || echo "$R"
