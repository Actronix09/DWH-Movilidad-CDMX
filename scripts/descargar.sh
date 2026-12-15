#!/usr/bin/env bash
# Descarga los CSV de afluencia diaria del Portal de Datos Abiertos de la CDMX.
# Corte usado en la entrega: octubre de 2026 (archivos *_10_2026.csv).
set -euo pipefail
cd "$(dirname "$0")/../datos"

METRO="https://datos.cdmx.gob.mx/dataset/f2046fd5-51b5-4876-b008-bd65d95f9a02/resource/cce544e1-dc6b-42b4-bc27-0d8e6eb3ed72/download/afluenciastc_desglosado_10_2026.csv"
METROBUS="https://datos.cdmx.gob.mx/dataset/f0ff3759-5c5d-41fb-80cc-2a3c8bbab278/resource/d122639e-a56a-4f26-a8b7-983464d11aaa/download/afluenciamb_desglosado_10_2026.csv"

curl -fSL -o metro.csv "$METRO"
curl -fSL -o metrobus.csv "$METROBUS"
wc -l metro.csv metrobus.csv
sha256sum metro.csv metrobus.csv
