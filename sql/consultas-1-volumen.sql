-- =====================================================================
--  DWH de movilidad CDMX · consultas de análisis · 1 a 3 (volumen)
--  Corre con: ./scripts/consultas.sh
-- =====================================================================
\pset footer off
\pset numericlocale on

\echo '1 · Pasajeros por sistema y año, con subtotales (ROLLUP)'
SELECT coalesce(sistema, 'Total')   AS sistema,
       coalesce(anio::text, 'Todos') AS anio,
       sum(afluencia)                AS pasajeros
FROM dwh.v_afluencia_linea
GROUP BY ROLLUP (sistema, anio)
ORDER BY sistema NULLS LAST, anio NULLS LAST;

\echo '2 · Las 10 estaciones del Metro con más pasajeros en 2025'
SELECT rank() OVER (ORDER BY sum(afluencia) DESC) AS lugar,
       estacion, linea,
       sum(afluencia) AS pasajeros,
       round(sum(afluencia) FILTER (WHERE NOT es_fin_semana)::numeric
             / count(DISTINCT fecha) FILTER (WHERE NOT es_fin_semana)) AS promedio_entre_semana
FROM dwh.v_afluencia_estacion
WHERE anio = 2025
GROUP BY estacion, linea
ORDER BY pasajeros DESC
LIMIT 10;

\echo '3 · Promedio diario entre semana y en fin de semana (2025)'
SELECT sistema,
       round(sum(afluencia) FILTER (WHERE NOT es_fin_semana)
             / count(DISTINCT fecha) FILTER (WHERE NOT es_fin_semana)) AS entre_semana,
       round(sum(afluencia) FILTER (WHERE es_fin_semana)
             / count(DISTINCT fecha) FILTER (WHERE es_fin_semana))     AS fin_de_semana,
       round(100.0 * (sum(afluencia) FILTER (WHERE es_fin_semana)
                      / count(DISTINCT fecha) FILTER (WHERE es_fin_semana))
             / (sum(afluencia) FILTER (WHERE NOT es_fin_semana)
                / count(DISTINCT fecha) FILTER (WHERE NOT es_fin_semana)), 1) AS pct_fin_vs_semana
FROM dwh.v_afluencia_linea
WHERE anio = 2025
GROUP BY sistema;
