-- Tablas del almacén con sus columnas, renglones exactos y tamaño en disco
\pset footer off
\pset numericlocale on
SELECT n.nspname AS esquema,
       c.relname AS tabla,
       CASE c.relkind WHEN 'm' THEN 'vista materializada' ELSE 'tabla' END AS tipo,
       (SELECT count(*) FROM pg_attribute a
         WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped) AS columnas,
       (xpath('/row/n/text()',
              query_to_xml(format('SELECT count(*) AS n FROM %I.%I', n.nspname, c.relname),
                           false, true, '')))[1]::text::bigint AS renglones,
       pg_size_pretty(pg_total_relation_size(c.oid)) AS tamano
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('stg', 'dwh') AND c.relkind IN ('r', 'm')
ORDER BY n.nspname DESC, c.relname LIKE 'fact%' DESC, c.relkind, c.relname;
