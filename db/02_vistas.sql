-- =====================================================================
--  Vistas de análisis sobre la constelación
-- =====================================================================

-- Afluencia diaria por línea con todas sus dimensiones ya unidas
CREATE VIEW dwh.v_afluencia_linea AS
SELECT s.nombre      AS sistema,
       l.nombre      AS linea,
       f.fecha, f.anio, f.trimestre, f.mes, f.nombre_mes,
       f.dia_semana, f.nombre_dia, f.es_fin_semana,
       tp.nombre     AS tipo_pago,
       tp.es_gratuito,
       h.afluencia,
       h.es_estimado
FROM dwh.fact_afluencia_linea h
JOIN dwh.dim_fecha     f  USING (fecha_id)
JOIN dwh.dim_linea     l  USING (linea_id)
JOIN dwh.dim_sistema   s  USING (sistema_id)
JOIN dwh.dim_tipo_pago tp USING (tipo_pago_id);

-- Afluencia diaria por estación del Metro con sus dimensiones
CREATE VIEW dwh.v_afluencia_estacion AS
SELECT l.nombre      AS linea,
       e.nombre      AS estacion,
       e.es_correspondencia,
       f.fecha, f.anio, f.mes, f.nombre_mes, f.dia_semana, f.es_fin_semana,
       tp.nombre     AS tipo_pago,
       h.afluencia
FROM dwh.fact_afluencia_estacion h
JOIN dwh.dim_fecha     f  USING (fecha_id)
JOIN dwh.dim_estacion  e  USING (estacion_id)
JOIN dwh.dim_linea     l  USING (linea_id)
JOIN dwh.dim_tipo_pago tp USING (tipo_pago_id);

-- Cubo mensual sistema × año × mes × tipo de pago (se refresca al final del ETL)
CREATE MATERIALIZED VIEW dwh.mv_cubo_mensual AS
SELECT s.nombre  AS sistema,
       f.anio,
       f.mes,
       tp.nombre AS tipo_pago,
       sum(h.afluencia)::bigint AS afluencia,
       count(DISTINCT f.fecha)  AS dias
FROM dwh.fact_afluencia_linea h
JOIN dwh.dim_fecha     f  USING (fecha_id)
JOIN dwh.dim_linea     l  USING (linea_id)
JOIN dwh.dim_sistema   s  USING (sistema_id)
JOIN dwh.dim_tipo_pago tp USING (tipo_pago_id)
GROUP BY CUBE (s.nombre, f.anio, f.mes, tp.nombre)
WITH NO DATA;
