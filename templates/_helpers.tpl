{{/*
Expand the name of the chart.
*/}}
{{- define "superset-trino-keycloak.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "superset-trino-keycloak.fullname" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
PostgreSQL service name for the infra backend.
*/}}
{{- define "superset-trino-keycloak.postgresServiceName" -}}
{{- .Values.infra.postgres.serviceName | default (printf "%s-postgres" .Release.Name) }}
{{- end }}

{{/*
Redis service name for the infra backend.
*/}}
{{- define "superset-trino-keycloak.redisServiceName" -}}
{{- .Values.infra.redis.serviceName | default (printf "%s-redis" .Release.Name) }}
{{- end }}
