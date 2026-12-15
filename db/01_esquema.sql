-- =====================================================================
--  DWH de movilidad CDMX · esquema
--
--  stg  área de preparación: los CSV tal como vienen (todo como texto)
--       y la bitácora de calidad de la limpieza.
--  dwh  constelación de hechos con dimensiones compartidas:
--         fact_afluencia_estacion  día × estación × tipo de pago (Metro)
--         fact_afluencia_linea     día × línea    × tipo de pago (Metro y Metrobús)
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS unaccent;

CREATE SCHEMA IF NOT EXISTS stg;
CREATE SCHEMA IF NOT EXISTS dwh;

-- ---------------------------------------------------------------------
--  Preparación
-- ---------------------------------------------------------------------
CREATE TABLE stg.metro_crudo (
    fecha      text,
    mes        text,
    anio       text,
    linea      text,
    estacion   text,
    tipo_pago  text,
    afluencia  text
);

CREATE TABLE stg.metrobus_crudo (
    fecha      text,
    mes        text,
    anio       text,
    linea      text,
    tipo_pago  text,
    afluencia  text
);

-- Renglones ya limpios, en un solo formato para los dos sistemas
CREATE TABLE stg.afluencia_limpia (
    sistema      text    NOT NULL,
    fecha        date    NOT NULL,
    linea        text    NOT NULL,
    estacion     text,                 -- NULL en el Metrobús: la fuente no trae estación
    tipo_pago    text    NOT NULL,
    afluencia    integer NOT NULL,
    es_estimado  boolean NOT NULL      -- la fuente traía decimales y se redondeó
);

-- Qué arregló la limpieza y en cuántos renglones
CREATE TABLE stg.bitacora_calidad (
    id          serial PRIMARY KEY,
    sistema     text    NOT NULL,
    regla       text    NOT NULL,
    renglones   integer NOT NULL,
    ejemplo     text,
    registrado  timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
--  Dimensiones
-- ---------------------------------------------------------------------
CREATE TABLE dwh.dim_fecha (
    fecha_id        integer  PRIMARY KEY,           -- AAAAMMDD
    fecha           date     NOT NULL UNIQUE,
    anio            smallint NOT NULL,
    trimestre       smallint NOT NULL CHECK (trimestre BETWEEN 1 AND 4),
    mes             smallint NOT NULL CHECK (mes BETWEEN 1 AND 12),
    nombre_mes      text     NOT NULL,
    dia             smallint NOT NULL CHECK (dia BETWEEN 1 AND 31),
    dia_semana      smallint NOT NULL CHECK (dia_semana BETWEEN 1 AND 7),  -- 1 = lunes
    nombre_dia      text     NOT NULL,
    semana_iso      smallint NOT NULL,
    es_fin_semana   boolean  NOT NULL,
    CHECK (fecha_id = to_char(fecha, 'YYYYMMDD')::integer)
);

CREATE TABLE dwh.dim_sistema (
    sistema_id  smallint PRIMARY KEY,
    nombre      text NOT NULL UNIQUE,
    operador    text NOT NULL,
    modo        text NOT NULL CHECK (modo IN ('Tren subterráneo', 'Autobús de tránsito rápido'))
);

CREATE TABLE dwh.dim_linea (
    linea_id    smallserial PRIMARY KEY,
    sistema_id  smallint NOT NULL REFERENCES dwh.dim_sistema,
    clave       text     NOT NULL,                  -- 1, 2, …, 12, A, B
    nombre      text     NOT NULL,                  -- Línea 1, …
    UNIQUE (sistema_id, clave)
);

-- Una estación por línea: las de correspondencia aparecen una vez por cada línea
CREATE TABLE dwh.dim_estacion (
    estacion_id         serial   PRIMARY KEY,
    linea_id            smallint NOT NULL REFERENCES dwh.dim_linea,
    nombre              text     NOT NULL,
    es_correspondencia  boolean  NOT NULL,
    UNIQUE (linea_id, nombre)
);

CREATE TABLE dwh.dim_tipo_pago (
    tipo_pago_id  smallint PRIMARY KEY,
    nombre        text     NOT NULL UNIQUE,
    es_gratuito   boolean  NOT NULL,
    descripcion   text     NOT NULL
);

-- ---------------------------------------------------------------------
--  Hechos
-- ---------------------------------------------------------------------
CREATE TABLE dwh.fact_afluencia_estacion (
    fecha_id      integer  NOT NULL REFERENCES dwh.dim_fecha,
    estacion_id   integer  NOT NULL REFERENCES dwh.dim_estacion,
    tipo_pago_id  smallint NOT NULL REFERENCES dwh.dim_tipo_pago,
    afluencia     integer  NOT NULL CHECK (afluencia >= 0),
    PRIMARY KEY (fecha_id, estacion_id, tipo_pago_id)
);

CREATE TABLE dwh.fact_afluencia_linea (
    fecha_id      integer  NOT NULL REFERENCES dwh.dim_fecha,
    linea_id      smallint NOT NULL REFERENCES dwh.dim_linea,
    tipo_pago_id  smallint NOT NULL REFERENCES dwh.dim_tipo_pago,
    afluencia     integer  NOT NULL CHECK (afluencia >= 0),
    estaciones    smallint,             -- cuántas estaciones se sumaron (Metro); NULL en Metrobús
    es_estimado   boolean  NOT NULL DEFAULT false,
    origen        text     NOT NULL CHECK (origen IN ('suma de estaciones', 'fuente por línea')),
    PRIMARY KEY (fecha_id, linea_id, tipo_pago_id)
);

CREATE INDEX ON dwh.fact_afluencia_estacion (estacion_id);
CREATE INDEX ON dwh.fact_afluencia_estacion (tipo_pago_id);
CREATE INDEX ON dwh.fact_afluencia_linea (linea_id);
