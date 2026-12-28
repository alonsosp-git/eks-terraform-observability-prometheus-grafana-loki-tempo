{{/* Internal Network Load Balancer for Amazon Managed Grafana (built-in AWS cloud provider annotations) */}}
{{- define "lab.gateway" -}}
apiVersion: v1
kind: Service
metadata:
  name: {{ .name }}-gateway
  labels: { app.kubernetes.io/name: {{ .name }} }
  annotations:
    service.beta.kubernetes.io/aws-load-balancer-type: nlb
    service.beta.kubernetes.io/aws-load-balancer-internal: "true"
    service.beta.kubernetes.io/aws-load-balancer-cross-zone-load-balancing-enabled: "true"
spec:
  type: LoadBalancer
  {{- with .root.Values.gateway.sourceRanges }}
  loadBalancerSourceRanges: {{- toYaml . | nindent 4 }}
  {{- end }}
  selector: { app.kubernetes.io/name: {{ .name }} }
  ports:
    - { name: http, port: {{ .port }}, targetPort: http }
{{- end -}}
