{{- define "order-frontend.labels" -}}
app: order-frontend
app.kubernetes.io/name: order-frontend
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/part-of: order-service
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "order-frontend.selectorLabels" -}}
app: order-frontend
{{- end }}
