{{/* Pieces used by more than one template. */}}

{{- define "aurora.image" -}}
{{ .Values.image.repository }}:{{ required "image.tag is required" .Values.image.tag }}
{{- end }}

{{/* Labels on every object. Call with (dict "root" $ "name" "postgres"). */}}
{{- define "aurora.labels" -}}
{{ include "aurora.selector" . }}
app.kubernetes.io/part-of: aurora
app.kubernetes.io/managed-by: {{ .root.Release.Service }}
{{- end }}

{{/* Labels used to find pods. These can never change on a live Deployment. */}}
{{- define "aurora.selector" -}}
app.kubernetes.io/name: {{ .name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
{{- end }}

{{/* Pod settings. Call with the user number to run as. */}}
{{- define "aurora.podDefaults" -}}
automountServiceAccountToken: false
enableServiceLinks: false
securityContext:
  runAsNonRoot: true
  runAsUser: {{ . }}
  runAsGroup: {{ . }}
  fsGroup: {{ . }}
  seccompProfile: {type: RuntimeDefault}
{{- end }}

{{- define "aurora.lockedDown" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
capabilities: {drop: [ALL]}
{{- end }}

{{/* One variable read from the Secret. Call with (list $ "NAME" "key"). */}}
{{- define "aurora.fromSecret" -}}
- name: {{ index . 1 }}
  valueFrom:
    secretKeyRef: {name: {{ (index . 0).Values.secretName }}, key: {{ index . 2 }}}
{{- end }}

{{/* What every Aurora process needs to start. */}}
{{- define "aurora.env" -}}
{{ include "aurora.fromSecret" (list . "POSTGRES_PASSWORD" "postgres-password") }}
{{ include "aurora.fromSecret" (list . "SECRET_KEY" "secret-key") }}
- name: DATABASE_URL # $(...) is filled in by Kubernetes
  value: postgresql://aurora:$(POSTGRES_PASSWORD)@postgres:5432/aurora
{{- end }}
