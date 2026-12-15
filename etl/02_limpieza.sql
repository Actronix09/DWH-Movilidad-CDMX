-- =====================================================================
--  ETL · paso 2 · Limpieza
--  Arregla los problemas de calidad de la fuente, deja constancia de
--  cada uno en stg.bitacora_calidad y escribe stg.afluencia_limpia.
-- =====================================================================

-- Texto guardado dos veces como UTF-8 («LÃ­nea» → «Línea»)
CREATE OR REPLACE FUNCTION stg.arreglar_codificacion(t text) RETURNS text
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF t ~ '[ÃÂ]' THEN
        RETURN convert_from(convert_to(t, 'LATIN1'), 'UTF8');
    END IF;
    RETURN t;
EXCEPTION WHEN others THEN
    RETURN t;
END $$;

-- «Linea 1», «linea 1», «Línea 1» → «Línea 1»
CREATE OR REPLACE FUNCTION stg.normalizar_linea(t text) RETURNS text
LANGUAGE sql STABLE AS $$
    SELECT 'Línea ' || upper(btrim(regexp_replace(
               public.unaccent(lower(stg.arreglar_codificacion(t))), '^\s*linea\s*', '')))
$$;

-- Llave para comparar nombres sin acentos, mayúsculas ni espacios de más
CREATE OR REPLACE FUNCTION stg.llave_nombre(t text) RETURNS text
LANGUAGE sql STABLE AS $$
    SELECT regexp_replace(lower(public.unaccent(btrim(stg.arreglar_codificacion(t)))), '\s+', ' ', 'g')
$$;

-- ---------------------------------------------------------------------
--  Bitácora: lo que se encontró antes de limpiar
-- ---------------------------------------------------------------------
INSERT INTO stg.bitacora_calidad (sistema, regla, renglones, ejemplo)
SELECT 'Metro', 'Texto con doble codificación UTF-8, se decodificó', count(*),
       min(linea) FILTER (WHERE linea ~ '[ÃÂ]') || ' → '
           || stg.arreglar_codificacion(min(linea) FILTER (WHERE linea ~ '[ÃÂ]'))
FROM stg.metro_crudo
WHERE linea ~ '[ÃÂ]' OR estacion ~ '[ÃÂ]';

INSERT INTO stg.bitacora_calidad (sistema, regla, renglones, ejemplo)
SELECT sistema, 'Nombre de línea fuera del formato «Línea X», se unificó', count(*),
       string_agg(DISTINCT linea, ', ') FILTER (WHERE linea ~ ' 1$') || ' → Línea 1'
FROM (SELECT 'Metro' AS sistema, stg.arreglar_codificacion(linea) AS linea FROM stg.metro_crudo
      UNION ALL
      SELECT 'Metrobús', stg.arreglar_codificacion(linea) FROM stg.metrobus_crudo) x
WHERE linea <> stg.normalizar_linea(linea)
GROUP BY sistema;

-- Nombre canónico de cada estación: la variante con más acentos y
-- mayúsculas; si empatan, la que más se repite.
CREATE TEMP TABLE estacion_canonica AS
SELECT DISTINCT ON (llave) llave, nombre
FROM (SELECT stg.llave_nombre(estacion) AS llave,
             btrim(stg.arreglar_codificacion(estacion)) AS nombre,
             count(*) AS veces
      FROM stg.metro_crudo
      GROUP BY 1, 2) v
ORDER BY llave,
         length(nombre) - length(regexp_replace(nombre, '[^[:ascii:]]', '', 'g')) DESC,
         length(regexp_replace(nombre, '[^[:upper:]]', '', 'g')) DESC,
         veces DESC;

INSERT INTO stg.bitacora_calidad (sistema, regla, renglones, ejemplo)
SELECT 'Metro', 'Nombre de estación sin acentos o con otras mayúsculas, se unificó', count(*),
       (SELECT string_agg(DISTINCT btrim(stg.arreglar_codificacion(m2.estacion)) || ' → ' || c2.nombre, '; ')
        FROM (SELECT * FROM stg.metro_crudo
              WHERE btrim(stg.arreglar_codificacion(estacion)) IN ('Pantitlan', 'Peñón viejo')) m2
        JOIN estacion_canonica c2 ON c2.llave = stg.llave_nombre(m2.estacion))
FROM stg.metro_crudo m
JOIN estacion_canonica c ON c.llave = stg.llave_nombre(m.estacion)
WHERE btrim(stg.arreglar_codificacion(m.estacion)) <> c.nombre;

INSERT INTO stg.bitacora_calidad (sistema, regla, renglones, ejemplo)
SELECT 'Metrobús', 'Afluencia con decimales, se redondeó y se marcó como estimada', count(*),
       min(afluencia) || ' … ' || max(afluencia)
FROM stg.metrobus_crudo
WHERE afluencia !~ '^\d+$';

-- ---------------------------------------------------------------------
--  Renglones limpios
-- ---------------------------------------------------------------------
INSERT INTO stg.afluencia_limpia (sistema, fecha, linea, estacion, tipo_pago, afluencia, es_estimado)
SELECT 'Metro',
       m.fecha::date,
       stg.normalizar_linea(m.linea),
       c.nombre,
       initcap(btrim(m.tipo_pago)),
       m.afluencia::integer,
       false
FROM stg.metro_crudo m
JOIN estacion_canonica c ON c.llave = stg.llave_nombre(m.estacion);

INSERT INTO stg.afluencia_limpia (sistema, fecha, linea, estacion, tipo_pago, afluencia, es_estimado)
SELECT 'Metrobús',
       fecha::date,
       stg.normalizar_linea(linea),
       NULL,
       initcap(btrim(tipo_pago)),
       round(afluencia::numeric)::integer,
       afluencia !~ '^\d+$'
FROM stg.metrobus_crudo;

-- Después de unificar nombres no puede quedar el mismo hecho dos veces
DO $$
DECLARE repetidos integer;
BEGIN
    SELECT count(*) INTO repetidos FROM (
        SELECT 1 FROM stg.afluencia_limpia
        GROUP BY sistema, fecha, linea, estacion, tipo_pago
        HAVING count(*) > 1) d;
    IF repetidos > 0 THEN
        RAISE EXCEPTION 'Quedaron % hechos repetidos después de la limpieza', repetidos;
    END IF;
END $$;

SELECT sistema, regla, renglones, ejemplo FROM stg.bitacora_calidad ORDER BY id;
