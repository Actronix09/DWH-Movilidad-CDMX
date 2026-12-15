"""Gráfica del promedio diario de pasajeros por mes, Metro contra Metrobús.

Lee el almacén con psql dentro del contenedor y guarda docs/img/afluencia-mensual.png.
Uso: python3 scripts/grafica.py   (necesita matplotlib)
"""
import csv
import io
import os
import shutil
import subprocess
from datetime import date
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.dates as mdates

RAIZ = Path(__file__).resolve().parent.parent
MOTOR = os.environ.get("MOTOR") or ("podman" if shutil.which("podman") else "docker")
SQL = """
SELECT sistema, anio, mes, sum(afluencia)::numeric / count(DISTINCT fecha) AS diario
FROM dwh.v_afluencia_linea
GROUP BY sistema, anio, mes
ORDER BY sistema, anio, mes
"""

salida = subprocess.run(
    [MOTOR, "exec", "dwh-movilidad-db", "psql", "-X", "-U",
     os.environ.get("POSTGRES_USER", "movilidad"), "-d",
     os.environ.get("POSTGRES_DB", "movilidad_dw"), "--csv", "-c", SQL],
    check=True, capture_output=True, text=True).stdout

series = {}
for r in csv.DictReader(io.StringIO(salida)):
    series.setdefault(r["sistema"], []).append(
        (date(int(r["anio"]), int(r["mes"]), 1), float(r["diario"]) / 1e6))

FONDO, TEXTO, REJILLA = "#11161c", "#e6edf3", "#2a333c"
COLORES = {"Metro": "#f0883e", "Metrobús": "#58a6ff"}

fig, ax = plt.subplots(figsize=(11, 5.2), dpi=150)
fig.patch.set_facecolor(FONDO)
ax.set_facecolor(FONDO)
for sistema, puntos in series.items():
    x, y = zip(*puntos)
    ax.plot(x, y, color=COLORES.get(sistema), linewidth=2.2, label=sistema)
    ax.annotate(f"{y[-1]:.2f} M", (x[-1], y[-1]), xytext=(6, 0), textcoords="offset points",
                color=COLORES.get(sistema), va="center", fontsize=10)

ax.set_title("Promedio diario de pasajeros por mes · Metro y Metrobús CDMX, ene-2021 a oct-2026",
             color=TEXTO, fontsize=13, loc="left", pad=12)
ax.set_ylabel("Millones de pasajeros por día", color=TEXTO)
ax.set_ylim(bottom=0)
ax.xaxis.set_major_locator(mdates.YearLocator())
ax.xaxis.set_major_formatter(mdates.DateFormatter("%Y"))
ax.tick_params(colors=TEXTO)
ax.grid(axis="y", color=REJILLA, linewidth=0.8)
for lado in ("top", "right"):
    ax.spines[lado].set_visible(False)
for lado in ("left", "bottom"):
    ax.spines[lado].set_color(REJILLA)
ax.legend(frameon=False, labelcolor=TEXTO, loc="lower right")
fig.text(0.01, 0.01, "Fuente: Portal de Datos Abiertos de la CDMX · tablas dwh.fact_afluencia_linea y dwh.dim_fecha",
         color="#8b98a5", fontsize=8)
fig.tight_layout(rect=(0, 0.03, 1, 1))

destino = RAIZ / "docs" / "img" / "afluencia-mensual.png"
destino.parent.mkdir(parents=True, exist_ok=True)
fig.savefig(destino, facecolor=FONDO)
print(destino)
