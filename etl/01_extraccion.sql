-- =====================================================================
--  ETL · paso 1 · Extracción
--  Copia los dos CSV, sin tocarlos, al área de preparación.
-- =====================================================================
TRUNCATE stg.metro_crudo, stg.metrobus_crudo, stg.afluencia_limpia,
         stg.bitacora_calidad RESTART IDENTITY;

COPY stg.metro_crudo    FROM '/datos/metro.csv'    WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY stg.metrobus_crudo FROM '/datos/metrobus.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

SELECT 'stg.metro_crudo' AS tabla, count(*) AS renglones FROM stg.metro_crudo
UNION ALL
SELECT 'stg.metrobus_crudo', count(*) FROM stg.metrobus_crudo;
