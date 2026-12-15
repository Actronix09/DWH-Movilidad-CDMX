-- =====================================================================
--  DWH de movilidad CDMX · consultas de análisis · 4 a 7 (tendencias y cubo)
--  Corre con: ./scripts/consultas.sh
-- =====================================================================
\pset footer off
\pset numericlocale on

\echo '4 · Participación de cada tipo de pago por sistema y año (%)'
SELECT sistema, anio::text AS anio,
       round(100.0 * sum(afluencia) FILTER (WHERE tipo_pago = 'Boleto')    / sum(afluencia), 1) AS boleto,
       round(100.0 * sum(afluencia) FILTER (WHERE tipo_pago = 'Prepago')   / sum(afluencia), 1) AS prepago,
       round(100.0 * sum(afluencia) FILTER (WHERE tipo_pago = 'Gratuidad') / sum(afluencia), 1) AS gratuidad
FROM dwh.v_afluencia_linea
GROUP BY sistema, anio
ORDER BY sistema, anio;

\echo '5 · Recuperación: promedio diario de enero a octubre de cada año contra 2021'
WITH anual AS (
    SELECT sistema, anio, sum(afluencia)::numeric / count(DISTINCT fecha) AS diario
    FROM dwh.v_afluencia_linea
    WHERE mes <= 10
    GROUP BY sistema, anio
)
SELECT sistema, anio::text AS anio, round(diario) AS promedio_diario,
       round(100 * (diario / first_value(diario) OVER w - 1), 1) AS cambio_vs_2021_pct,
       round(100 * (diario / lag(diario) OVER w - 1), 1)         AS cambio_vs_anio_anterior_pct
FROM anual
WINDOW w AS (PARTITION BY sistema ORDER BY anio)
ORDER BY sistema, anio;

\echo '6 · Línea con más pasajeros de cada sistema en 2025 y su peso en el sistema'
SELECT sistema, linea, pasajeros, pct_del_sistema
FROM (SELECT sistema, linea, sum(afluencia) AS pasajeros,
             round(100.0 * sum(afluencia) / sum(sum(afluencia)) OVER (PARTITION BY sistema), 1) AS pct_del_sistema,
             row_number() OVER (PARTITION BY sistema ORDER BY sum(afluencia) DESC) AS r
      FROM dwh.v_afluencia_linea
      WHERE anio = 2025
      GROUP BY sistema, linea) x
WHERE r <= 3
ORDER BY sistema, pasajeros DESC;

\echo '7 · Cubo mensual: cortes de 2025 por sistema y tipo de pago (CUBE)'
SELECT coalesce(c.sistema, '(todos)')   AS sistema,
       coalesce(c.tipo_pago, '(todos)') AS tipo_pago,
       c.afluencia AS pasajeros
FROM dwh.mv_cubo_mensual c
WHERE c.anio = 2025 AND c.mes IS NULL
ORDER BY c.sistema IS NULL, c.sistema, c.tipo_pago IS NULL, c.tipo_pago;
