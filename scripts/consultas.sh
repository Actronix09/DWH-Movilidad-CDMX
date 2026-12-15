#!/usr/bin/env bash
# Corre las consultas de análisis sobre el almacén ya cargado.
# Sin argumentos corre todas; con uno corre solo ese archivo de sql/.
set -euo pipefail
cd "$(dirname "$0")/.."
COMPOSE="${COMPOSE:-$(command -v podman >/dev/null && echo 'podman compose' || echo 'docker compose')}"
archivos=("$@"); [ ${#archivos[@]} -eq 0 ] && archivos=(sql/consultas-*.sql)
for f in "${archivos[@]}"; do
  $COMPOSE exec -T db psql -X -U "${POSTGRES_USER:-movilidad}" -d "${POSTGRES_DB:-movilidad_dw}" \
    -f "/consultas/$(basename "$f")" 2>&1 | grep -v 'external compose provider'
done
