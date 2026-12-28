#!/usr/bin/env bash
# Removes the exporter sidecar again (restores the course's nginx Deployment) and the metrics Service.
set -euo pipefail
kubectl patch deployment nginx --type json -p '[{"op":"remove","path":"/spec/template/spec/containers/1"},{"op":"remove","path":"/spec/template/spec/volumes"},{"op":"remove","path":"/spec/template/spec/containers/0/volumeMounts"}]' || true
kubectl delete service nginx-metrics configmap nginx-status --ignore-not-found
