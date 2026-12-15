-- =====================================================================
--  ETL · paso 4 · Hechos
-- =====================================================================

-- Metro por estación, al grano de la fuente
INSERT INTO dwh.fact_afluencia_estacion (fecha_id, estacion_id, tipo_pago_id, afluencia)
SELECT f.fecha_id, e.estacion_id, tp.tipo_pago_id, a.afluencia
FROM stg.afluencia_limpia a
JOIN dwh.dim_fecha     f  ON f.fecha  = a.fecha
JOIN dwh.dim_linea     l  ON l.nombre = a.linea AND l.sistema_id = 1
JOIN dwh.dim_estacion  e  ON e.linea_id = l.linea_id AND e.nombre = a.estacion
JOIN dwh.dim_tipo_pago tp ON tp.nombre = a.tipo_pago
WHERE a.sistema = 'Metro';

-- Metro por línea: se suman sus estaciones para compararlo con el Metrobús
INSERT INTO dwh.fact_afluencia_linea
       (fecha_id, linea_id, tipo_pago_id, afluencia, estaciones, es_estimado, origen)
SELECT h.fecha_id, e.linea_id, h.tipo_pago_id, sum(h.afluencia), count(*), false, 'suma de estaciones'
FROM dwh.fact_afluencia_estacion h
JOIN dwh.dim_estacion e USING (estacion_id)
GROUP BY h.fecha_id, e.linea_id, h.tipo_pago_id;

-- Metrobús por línea, al grano de la fuente
INSERT INTO dwh.fact_afluencia_linea
       (fecha_id, linea_id, tipo_pago_id, afluencia, estaciones, es_estimado, origen)
SELECT f.fecha_id, l.linea_id, tp.tipo_pago_id, a.afluencia, NULL, a.es_estimado, 'fuente por línea'
FROM stg.afluencia_limpia a
JOIN dwh.dim_fecha     f  ON f.fecha  = a.fecha
JOIN dwh.dim_linea     l  ON l.nombre = a.linea AND l.sistema_id = 2
JOIN dwh.dim_tipo_pago tp ON tp.nombre = a.tipo_pago
WHERE a.sistema = 'Metrobús';

REFRESH MATERIALIZED VIEW dwh.mv_cubo_mensual;
ANALYZE dwh.fact_afluencia_estacion, dwh.fact_afluencia_linea;

SELECT 'fact_afluencia_estacion' AS hechos, count(*) AS renglones FROM dwh.fact_afluencia_estacion
UNION ALL SELECT 'fact_afluencia_linea', count(*) FROM dwh.fact_afluencia_linea
UNION ALL SELECT 'mv_cubo_mensual',     count(*) FROM dwh.mv_cubo_mensual;
