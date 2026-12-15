-- =====================================================================
--  ETL · paso 5 · Verificación
--  Compara lo cargado contra los CSV crudos. Si una comprobación falla,
--  el ETL termina con error.
-- =====================================================================
CREATE TEMP TABLE comprobacion AS
WITH c AS (
    SELECT 1 AS n, 'Renglones del Metro: CSV = hechos por estación' AS comprobacion,
           (SELECT count(*) FROM stg.metro_crudo)::numeric AS esperado,
           (SELECT count(*) FROM dwh.fact_afluencia_estacion)::numeric AS obtenido
    UNION ALL
    SELECT 2, 'Renglones del Metrobús: CSV = hechos por línea',
           (SELECT count(*) FROM stg.metrobus_crudo),
           (SELECT count(*) FROM dwh.fact_afluencia_linea l JOIN dwh.dim_linea d USING (linea_id) WHERE d.sistema_id = 2)
    UNION ALL
    SELECT 3, 'Pasajeros del Metro: CSV = hechos por estación',
           (SELECT sum(afluencia::numeric) FROM stg.metro_crudo),
           (SELECT sum(afluencia) FROM dwh.fact_afluencia_estacion)
    UNION ALL
    SELECT 4, 'Pasajeros del Metro: estaciones = suma por línea',
           (SELECT sum(afluencia) FROM dwh.fact_afluencia_estacion),
           (SELECT sum(afluencia) FROM dwh.fact_afluencia_linea l JOIN dwh.dim_linea d USING (linea_id) WHERE d.sistema_id = 1)
    UNION ALL
    SELECT 5, 'Pasajeros del Metrobús: CSV redondeado = hechos',
           (SELECT sum(round(afluencia::numeric)) FROM stg.metrobus_crudo),
           (SELECT sum(afluencia) FROM dwh.fact_afluencia_linea l JOIN dwh.dim_linea d USING (linea_id) WHERE d.sistema_id = 2)
    UNION ALL
    SELECT 6, 'Días sin hueco: calendario = días con datos del Metro',
           (SELECT count(*) FROM dwh.dim_fecha),
           (SELECT count(DISTINCT fecha_id) FROM dwh.fact_afluencia_estacion)
    UNION ALL
    SELECT 7, 'Días sin hueco: calendario = días con datos del Metrobús',
           (SELECT count(*) FROM dwh.dim_fecha),
           (SELECT count(DISTINCT fecha_id) FROM dwh.fact_afluencia_linea l JOIN dwh.dim_linea d USING (linea_id) WHERE d.sistema_id = 2)
    UNION ALL
    SELECT 8, 'Estaciones sin variantes de nombre (Metro, por línea)',
           (SELECT count(DISTINCT (stg.normalizar_linea(linea), stg.llave_nombre(estacion))) FROM stg.metro_crudo),
           (SELECT count(*) FROM dwh.dim_estacion)
)
SELECT n, comprobacion, esperado, obtenido,
       CASE WHEN esperado = obtenido THEN '✔' ELSE '✘' END AS ok
FROM c;

SELECT comprobacion, esperado, obtenido, ok FROM comprobacion ORDER BY n;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM comprobacion WHERE ok = '✘') THEN
        RAISE EXCEPTION 'La verificación del ETL falló';
    END IF;
END $$;
