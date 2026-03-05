{{/*
Cyclops Helm Chart — Helper Templates
*/}}

{{/* Full image URL for Cyclops services */}}
{{- define "cyclops.image" -}}
{{- printf "%s/%s:%s" .Values.global.imageRegistry .serviceName .Values.global.imageTag -}}
{{- end -}}

{{/* Standard labels for all resources */}}
{{- define "cyclops.labels" -}}
app.kubernetes.io/name: cyclops
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Values.global.imageTag | quote }}
app.kubernetes.io/part-of: cyclops
{{- end -}}

{{/* Selector labels for a specific component */}}
{{- define "cyclops.selectorLabels" -}}
app: {{ .component }}
app.kubernetes.io/name: cyclops
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{/* imagePullSecrets block */}}
{{- define "cyclops.imagePullSecrets" -}}
imagePullSecrets:
  - name: {{ .Values.global.imagePullSecretName }}
{{- end -}}

{{/* PostgreSQL connection URL */}}
{{- define "cyclops.postgresUrl" -}}
{{- printf "postgresql://%s:%s@postgresql:5432/%s" .Values.postgresql.username .Values.postgresql.password .Values.postgresql.database -}}
{{- end -}}

{{/* Redis URL */}}
{{- define "cyclops.redisUrl" -}}
{{- printf "redis://:%s@redis:6379/0" .Values.redis.password -}}
{{- end -}}

{{/* RabbitMQ URL */}}
{{- define "cyclops.rabbitmqUrl" -}}
{{- printf "amqp://%s:%s@rabbitmq:5672/" .Values.rabbitmq.username .Values.rabbitmq.password -}}
{{- end -}}

{{/* ClickHouse URL */}}
{{- define "cyclops.clickhouseUrl" -}}
{{- printf "clickhouse://%s:%s@clickhouse:9000/cyclops" .Values.clickhouse.username .Values.clickhouse.password -}}
{{- end -}}

{{/* Neo4j URL */}}
{{- define "cyclops.neo4jUrl" -}}
{{- printf "bolt://neo4j:%s@neo4j:7687" .Values.neo4j.password -}}
{{- end -}}
