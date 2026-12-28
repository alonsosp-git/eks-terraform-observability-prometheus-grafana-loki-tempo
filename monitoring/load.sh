#!/usr/bin/env bash
# Sends a steady stream of requests to nginx from inside the cluster, to see the request graphs move and to make the
# NginxHighRequestRate alert fire (about 2 minutes). Ctrl+C stops it (the pod is removed).
#   bash monitoring/load.sh
trap 'kubectl delete pod nginx-load --ignore-not-found --now > /dev/null' EXIT
kubectl delete pod nginx-load --ignore-not-found --now > /dev/null
kubectl run nginx-load --image=busybox:1.36 --restart=Never --command -- \
  sh -c 'while true; do for i in 1 2 3 4 5 6 7 8 9 10; do wget -q -O /dev/null http://nginx; done; sleep 0.5; done'
echo "Load running (about 20 requests/s). Watch Grafana > EKS Foundations - Overview, and Alerting / Alertmanager. Ctrl+C to stop."
kubectl wait --for=condition=Ready pod/nginx-load --timeout=120s > /dev/null && kubectl logs -f nginx-load
