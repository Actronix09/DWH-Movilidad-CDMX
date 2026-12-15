#!/usr/bin/env bash
# Corre el ETL completo dentro del contenedor de la base:
# carga cruda → limpieza → dimensiones → hechos → verificación.
set -euo pipefail
cd "$(dirname "$0")/.."
COMPOSE="${COMPOSE:-$(command -v podman >/dev/null && echo 'podman compose' || echo 'docker compose')}"
USR="${POSTGRES_USER:-movilidad}"; DB="${POSTGRES_DB:-movilidad_dw}"

for paso in etl/0*.sql; do
  echo "== $paso"
  $COMPOSE exec -T db psql -X -q -v ON_ERROR_STOP=1 -U "$USR" -d "$DB" -f "/$paso" 2>&1 | grep -v 'external compose provider'
done
