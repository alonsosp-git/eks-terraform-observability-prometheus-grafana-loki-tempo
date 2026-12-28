#!/usr/bin/env bash
# Adds Prometheus metrics to the nginx Deployment of the EKS Foundations course without changing its files:
# deploy the course's nginx first (kubectl apply -f k8s/ in eks-foundations-starter), then run
#   bash monitoring/nginx/enable-nginx-metrics.sh
set -euo pipefail
D="$(cd "$(dirname "$0")" && pwd)"
kubectl get deployment nginx >/dev/null 2>&1 || { echo "Deployment nginx not found: apply the course's k8s/ manifests first."; exit 1; }
kubectl apply -f "$D/nginx-status-configmap.yaml" -f "$D/nginx-metrics-service.yaml"
kubectl patch deployment nginx --type strategic --patch-file "$D/nginx-exporter-patch.yaml"
kubectl rollout status deployment/nginx --timeout=180s
kubectl get pods -l app=nginx        # 2/2 Running = nginx + exporter
