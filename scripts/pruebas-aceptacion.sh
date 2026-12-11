#!/bin/bash
# Pruebas de aceptacion: validan el flujo de negocio completo contra un entorno desplegado.
# Si alguna falla, el script termina con error y el pipeline NO despliega a produccion.
# Uso con Istio (una sola URL):      bash scripts/pruebas-aceptacion.sh http://localhost:8080
# Uso en el pipeline (dos URLs):      bash scripts/pruebas-aceptacion.sh http://localhost:8081 http://localhost:8000
set -u
BASE_URL="${1:-http://localhost:8080}"
PEDIDOS_URL="${2:-$BASE_URL}"
RESPUESTA=$(mktemp)
FALLAS=0

echo "Esperando que el entorno responda en $BASE_URL ..."
for i in $(seq 1 30); do
  curl -sf "$BASE_URL/api/productos" > /dev/null && break
  [ "$i" -eq 30 ] && { echo "El entorno no respondio a tiempo"; exit 1; }
  sleep 5
done

# verificar <nombre> <codigo esperado> <metodo> <ruta> [cuerpo JSON]
verificar() {
  local nombre="$1" esperado="$2" metodo="$3" ruta="$4" cuerpo="${5:-}" codigo url
  # Las rutas de ms-pedidos van a PEDIDOS_URL, el resto a ms-productos
  case "$ruta" in
    /pedidos*|/health) url="$PEDIDOS_URL$ruta" ;;
    *) url="$BASE_URL$ruta" ;;
  esac
  if [ -n "$cuerpo" ]; then
    codigo=$(curl -s -o "$RESPUESTA" -w "%{http_code}" -X "$metodo" "$url" \
      -H "Content-Type: application/json" -d "$cuerpo")
  else
    codigo=$(curl -s -o "$RESPUESTA" -w "%{http_code}" -X "$metodo" "$url")
  fi
  if [ "$codigo" = "$esperado" ]; then
    echo "OK    $nombre ($codigo)"
  else
    echo "FALLA $nombre: se esperaba $esperado y se obtuvo $codigo"
    FALLAS=$((FALLAS + 1))
  fi
}

# contiene <nombre> <texto esperado en la ultima respuesta>
contiene() {
  if grep -q "$2" "$RESPUESTA"; then
    echo "OK    $1"
  else
    echo "FALLA $1: la respuesta no contiene $2"
    FALLAS=$((FALLAS + 1))
  fi
}

verificar "Catalogo de productos disponible" 200 GET /api/productos
contiene  "Catalogo trae el producto 1" '"nombre":"Teclado mecanico"'

verificar "Crear pedido valido" 201 POST /pedidos '{"producto_id": 1, "cantidad": 2}'
contiene  "Total del pedido calculado (2 x 45990)" '"total":91980'

verificar "Stock descontado en ms-productos" 200 GET /api/productos/1
contiene  "Stock del producto 1 baja de 10 a 8" '"stock":8'

verificar "Pedido de producto inexistente" 404 POST /pedidos '{"producto_id": 99, "cantidad": 1}'
verificar "Pedido sin stock suficiente" 409 POST /pedidos '{"producto_id": 3, "cantidad": 999}'
verificar "Pedido con cantidad invalida" 422 POST /pedidos '{"producto_id": 1, "cantidad": 0}'
verificar "Salud de ms-pedidos" 200 GET /health

rm -f "$RESPUESTA"
if [ "$FALLAS" -gt 0 ]; then
  echo "Pruebas de aceptacion FALLIDAS: $FALLAS"
  exit 1
fi
echo "Todas las pruebas de aceptacion pasaron"
