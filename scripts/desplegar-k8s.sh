#!/bin/bash
# Despliega los manifiestos de k8s/ con las imagenes del commit actual (trazabilidad por SHA).
# Requiere las variables IMG_PRODUCTOS e IMG_PEDIDOS y un cluster con Istio instalado.
set -euo pipefail
: "${IMG_PRODUCTOS:?Falta IMG_PRODUCTOS}" "${IMG_PEDIDOS:?Falta IMG_PEDIDOS}"

TMP=$(mktemp -d)
cp k8s/*.yaml "$TMP"/
sed -i "s#image: .*ms-productos.*#image: ${IMG_PRODUCTOS}#" "$TMP/ms-productos.yaml"
sed -i "s#image: .*ms-pedidos.*#image: ${IMG_PEDIDOS}#" "$TMP/ms-pedidos.yaml"

kubectl apply -f "$TMP/00-namespace.yaml"
kubectl apply -f "$TMP"/
kubectl rollout status deployment/ms-productos -n tienda --timeout=300s
kubectl rollout status deployment/ms-pedidos -n tienda --timeout=180s
kubectl get pods -n tienda -o wide
kubectl get hpa -n tienda
