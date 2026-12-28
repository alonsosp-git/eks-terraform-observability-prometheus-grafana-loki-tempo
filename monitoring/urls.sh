#!/usr/bin/env bash
# Where the observability pieces are (reads the Terraform outputs of terraform/).
#   bash monitoring/urls.sh
cd "$(dirname "$0")/../terraform" || exit 1
MODE="$(terraform output -raw grafana_mode 2>/dev/null)"
echo "Grafana ($MODE): $(terraform output -raw grafana_url 2>/dev/null)"
if [ "$MODE" = "managed" ]; then
  echo "  sign-in: AWS IAM Identity Center (your Identity Center user must be assigned to the workspace)"
else
  echo "  open:    kubectl -n monitoring port-forward svc/grafana 3000:80   then http://localhost:3000"
  echo "  user:    admin   password: $(eval "$(terraform output -raw grafana_admin_password_command)" 2>/dev/null)"
fi
echo
echo "Amazon Managed Service for Prometheus workspace: $(terraform output -raw amp_workspace_id 2>/dev/null)"
echo "  remote write: $(terraform output -raw amp_remote_write_url 2>/dev/null)"
echo "  query:        $(terraform output -raw amp_query_url 2>/dev/null)"
echo
echo "Loki:  $(terraform output -raw loki_url 2>/dev/null)   bucket: $(terraform output -raw loki_bucket 2>/dev/null)"
echo "Tempo: $(terraform output -raw tempo_url 2>/dev/null)   bucket: $(terraform output -raw tempo_bucket 2>/dev/null)"
echo
kubectl -n monitoring get prometheusagent,pods 2>/dev/null
echo
echo "Check that metrics arrive:  bash monitoring/query.sh 'count by (job) (up)'"
