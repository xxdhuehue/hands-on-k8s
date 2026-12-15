{{/*
Common labels for every resource.
*/}}
{{- define "order-service.labels" -}}
app: order-service
app.kubernetes.io/name: order-service
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/part-of: order-service
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels — must match the pod template labels for the Service/Deployment to work.
*/}}
{{- define "order-service.selectorLabels" -}}
app: order-service
{{- end }}
