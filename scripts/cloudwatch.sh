#!/bin/bash
# Crea (o actualiza) el dashboard y las alarmas de CloudWatch del proyecto.
# Usa las metricas y logs que envia Container Insights (addon en eks/cluster.yaml).
set -euo pipefail
CLUSTER=tienda-cluster
NS=tienda
REGION=us-east-1

# ---------- Dashboard: CPU, memoria, pods, reinicios y logs ----------
cat > /tmp/dashboard.json <<EOF
{
  "widgets": [
    { "type": "metric", "width": 12, "height": 6,
      "properties": { "title": "CPU por servicio (%)", "region": "$REGION", "stat": "Average", "period": 60,
        "metrics": [
          ["ContainerInsights", "pod_cpu_utilization", "ClusterName", "$CLUSTER", "Namespace", "$NS", "PodName", "ms-productos"],
          ["...", "ms-pedidos"] ] } },
    { "type": "metric", "width": 12, "height": 6,
      "properties": { "title": "Memoria por servicio (%)", "region": "$REGION", "stat": "Average", "period": 60,
        "metrics": [
          ["ContainerInsights", "pod_memory_utilization", "ClusterName", "$CLUSTER", "Namespace", "$NS", "PodName", "ms-productos"],
          ["...", "ms-pedidos"] ] } },
    { "type": "metric", "width": 12, "height": 6,
      "properties": { "title": "Pods en ejecucion (disponibilidad)", "region": "$REGION", "stat": "Average", "period": 60,
        "metrics": [
          ["ContainerInsights", "service_number_of_running_pods", "ClusterName", "$CLUSTER", "Namespace", "$NS", "Service", "ms-productos"],
          ["...", "ms-pedidos"] ] } },
    { "type": "metric", "width": 12, "height": 6,
      "properties": { "title": "Reinicios de contenedores (errores)", "region": "$REGION", "stat": "Sum", "period": 60,
        "metrics": [
          ["ContainerInsights", "pod_number_of_container_restarts", "ClusterName", "$CLUSTER", "Namespace", "$NS", "PodName", "ms-productos"],
          ["...", "ms-pedidos"] ] } },
    { "type": "log", "width": 24, "height": 6,
      "properties": { "title": "Ultimos logs de la aplicacion", "region": "$REGION", "view": "table",
        "query": "SOURCE '/aws/containerinsights/$CLUSTER/application' | fields @timestamp, kubernetes.pod_name, log | filter kubernetes.namespace_name = '$NS' | sort @timestamp desc | limit 50" } }
  ]
}
EOF
aws cloudwatch put-dashboard --region "$REGION" --dashboard-name tienda-dashboard --dashboard-body file:///tmp/dashboard.json
echo "Dashboard tienda-dashboard listo"

# ---------- Alarmas: avisan si un servicio se reinicia o se queda sin pods ----------
for SERVICIO in ms-productos ms-pedidos; do
  aws cloudwatch put-metric-alarm --region "$REGION" \
    --alarm-name "$SERVICIO-reinicios" \
    --alarm-description "El contenedor de $SERVICIO se reinicio (posible caida)" \
    --namespace ContainerInsights --metric-name pod_number_of_container_restarts \
    --dimensions Name=ClusterName,Value=$CLUSTER Name=Namespace,Value=$NS Name=PodName,Value=$SERVICIO \
    --statistic Sum --period 60 --evaluation-periods 1 \
    --threshold 0 --comparison-operator GreaterThanThreshold \
    --treat-missing-data notBreaching

  aws cloudwatch put-metric-alarm --region "$REGION" \
    --alarm-name "$SERVICIO-sin-pods" \
    --alarm-description "$SERVICIO no tiene pods en ejecucion (servicio caido)" \
    --namespace ContainerInsights --metric-name service_number_of_running_pods \
    --dimensions Name=ClusterName,Value=$CLUSTER Name=Namespace,Value=$NS Name=Service,Value=$SERVICIO \
    --statistic Average --period 60 --evaluation-periods 2 \
    --threshold 1 --comparison-operator LessThanThreshold \
    --treat-missing-data breaching
  echo "Alarmas de $SERVICIO listas"
done
