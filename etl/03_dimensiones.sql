-- =====================================================================
--  ETL · paso 3 · Dimensiones
-- =====================================================================
TRUNCATE dwh.fact_afluencia_estacion, dwh.fact_afluencia_linea,
         dwh.dim_estacion, dwh.dim_linea, dwh.dim_sistema,
         dwh.dim_tipo_pago, dwh.dim_fecha RESTART IDENTITY;

-- Fecha: un renglón por día entre el primero y el último de la fuente
INSERT INTO dwh.dim_fecha
SELECT to_char(d, 'YYYYMMDD')::integer,
       d::date,
       extract(year    FROM d),
       extract(quarter FROM d),
       extract(month   FROM d),
       (ARRAY['Enero','Febrero','Marzo','Abril','Mayo','Junio','Julio',
              'Agosto','Septiembre','Octubre','Noviembre','Diciembre'])[extract(month FROM d)],
       extract(day     FROM d),
       extract(isodow  FROM d),
       (ARRAY['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'])[extract(isodow FROM d)],
       extract(week    FROM d),
       extract(isodow  FROM d) IN (6, 7)
FROM generate_series((SELECT min(fecha) FROM stg.afluencia_limpia),
                     (SELECT max(fecha) FROM stg.afluencia_limpia),
                     interval '1 day') AS d;

INSERT INTO dwh.dim_sistema VALUES
    (1, 'Metro',    'Sistema de Transporte Colectivo', 'Tren subterráneo'),
    (2, 'Metrobús', 'Metrobús de la Ciudad de México', 'Autobús de tránsito rápido');

INSERT INTO dwh.dim_tipo_pago VALUES
    (1, 'Boleto',    false, 'Boleto de un viaje (solo en el Metro)'),
    (2, 'Prepago',   false, 'Tarjeta de Movilidad Integrada'),
    (3, 'Gratuidad', true,  'Acceso sin costo para quienes tienen derecho a gratuidad');

-- Línea: las claves numéricas primero y en orden, luego A y B
INSERT INTO dwh.dim_linea (sistema_id, clave, nombre)
SELECT s.sistema_id, substr(l.linea, 7), l.linea
FROM (SELECT DISTINCT sistema, linea FROM stg.afluencia_limpia) l
JOIN dwh.dim_sistema s ON s.nombre = l.sistema
ORDER BY s.sistema_id,
         CASE WHEN substr(l.linea, 7) ~ '^\d+$' THEN substr(l.linea, 7)::integer ELSE 100 END,
         substr(l.linea, 7);

-- Estación (solo Metro): es de correspondencia si aparece en más de una línea
INSERT INTO dwh.dim_estacion (linea_id, nombre, es_correspondencia)
SELECT l.linea_id, e.estacion,
       count(*) OVER (PARTITION BY e.estacion) > 1
FROM (SELECT DISTINCT linea, estacion FROM stg.afluencia_limpia WHERE sistema = 'Metro') e
JOIN dwh.dim_linea l ON l.nombre = e.linea AND l.sistema_id = 1
ORDER BY l.linea_id, e.estacion;

SELECT 'dim_fecha' AS dimension, count(*) AS renglones FROM dwh.dim_fecha
UNION ALL SELECT 'dim_sistema',   count(*) FROM dwh.dim_sistema
UNION ALL SELECT 'dim_linea',     count(*) FROM dwh.dim_linea
UNION ALL SELECT 'dim_estacion',  count(*) FROM dwh.dim_estacion
UNION ALL SELECT 'dim_tipo_pago', count(*) FROM dwh.dim_tipo_pago;
