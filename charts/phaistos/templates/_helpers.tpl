{{- define "phaistos.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "phaistos.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "phaistos.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "phaistos.selectorLabels" -}}
app.kubernetes.io/name: {{ include "phaistos.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "phaistos.labels" -}}
helm.sh/chart: {{ include "phaistos.chart" . }}
{{ include "phaistos.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "phaistos.image" -}}
{{ .Values.image.repository }}:{{ .Values.image.tag | default .Chart.AppVersion }}
{{- end }}

{{- define "phaistos.secretName" -}}
{{- if .Values.secret.existingSecret }}
{{- .Values.secret.existingSecret }}
{{- else }}
{{- include "phaistos.fullname" . }}
{{- end }}
{{- end }}

{{- define "phaistos.allowedHosts" -}}
{{- $hosts := list "localhost" "127.0.0.1" }}
{{- if .Values.ingress.enabled }}
{{- $hosts = concat $hosts .Values.ingress.hosts }}
{{- end }}
{{- $hosts = concat $hosts .Values.django.extraAllowedHosts }}
{{- $hosts | uniq | join "," }}
{{- end }}

{{/*
CSRF trusted origins: django.csrfTrustedOrigins if set, otherwise
http:// and https:// for every ingress host.
*/}}
{{- define "phaistos.csrfTrustedOrigins" -}}
{{- if .Values.django.csrfTrustedOrigins }}
{{- join "," .Values.django.csrfTrustedOrigins }}
{{- else if .Values.ingress.enabled }}
{{- $origins := list }}
{{- range .Values.ingress.hosts }}
{{- $origins = append $origins (printf "https://%s" .) }}
{{- $origins = append $origins (printf "http://%s" .) }}
{{- end }}
{{- join "," $origins }}
{{- end }}
{{- end }}

{{- define "phaistos.probeHost" -}}
{{- if .Values.probes.host }}
{{- .Values.probes.host }}
{{- else if and .Values.ingress.enabled .Values.ingress.hosts }}
{{- first .Values.ingress.hosts }}
{{- else }}
{{- "localhost" }}
{{- end }}
{{- end }}

{{/* Environment shared by the web pods and the migration job */}}
{{- define "phaistos.env" -}}
- name: DJANGO_SETTINGS_MODULE
  value: {{ .Values.django.settingsModule | quote }}
- name: ALLOWED_HOSTS
  value: {{ include "phaistos.allowedHosts" . | quote }}
- name: CSRF_TRUSTED_ORIGINS
  value: {{ include "phaistos.csrfTrustedOrigins" . | quote }}
- name: SECURE_PROXY_SSL_HEADER
  value: {{ .Values.django.secureProxySslHeader | quote }}
- name: DB_HOST
  value: {{ .Values.database.host | quote }}
- name: DB_PORT
  value: {{ .Values.database.port | quote }}
- name: DB_NAME
  value: {{ .Values.database.name | quote }}
- name: DB_USER
  value: {{ .Values.database.user | quote }}
- name: SECRET_KEY
  valueFrom:
    secretKeyRef:
      name: {{ include "phaistos.secretName" . }}
      key: SECRET_KEY
- name: DB_PASS
  valueFrom:
    secretKeyRef:
      name: {{ include "phaistos.secretName" . }}
      key: DB_PASS
{{- with .Values.extraEnv }}
{{ toYaml . }}
{{- end }}
{{- end }}
