# DWH de movilidad CDMX

Data warehouse de la afluencia diaria del **Metro** y del **Metrobús** de la Ciudad de México, de enero de 2021 a octubre de 2026. Es la Tarea 5 (DWH) de Bases de Datos, grupo 3CV4, equipo Sistema-Comandas-Damas-Hernandez. Usamos datos distintos a los proyectos del semestre (sismos, consumo de agua, obras públicas y nuestro sistema de comandas).

El almacén responde preguntas como cuántas personas mueve cada sistema, qué estaciones son las más concurridas, cuánto se recuperó la afluencia desde 2021 o qué tanto pesa la gratuidad. Todo corre en PostgreSQL 16 dentro de un contenedor y el ETL es SQL puro.

| | |
| :-- | :-- |
| **Hechos** | 1,246,050 renglones día × estación × tipo de pago (Metro) y 106,500 día × línea × tipo de pago (Metro y Metrobús) |
| **Pasajeros cargados** | 6,417,223,013 del Metro y 2,708,471,977 del Metrobús, iguales a la suma de los CSV |
| **Dimensiones** | Fecha (2,130 días), sistema (2), línea (19), estación (195) y tipo de pago (3) |
| **Calidad** | 5 reglas de limpieza registradas en `stg.bitacora_calidad` y 8 comprobaciones contra los CSV, todas ✔ |

![Promedio diario de pasajeros por mes](docs/img/afluencia-mensual.png)

## Fuente de los datos

Portal de Datos Abiertos de la Ciudad de México, archivos «desglosados» con corte a octubre de 2026:

| Conjunto | Archivo | Renglones | Columnas |
| :-- | :-- | --: | :-- |
| [Afluencia diaria del Metro CDMX](https://datos.cdmx.gob.mx/dataset/afluencia-diaria-del-metro-cdmx) | `afluenciastc_desglosado_10_2026.csv` (73 MB) | 1,246,050 | fecha, mes, anio, linea, estacion, tipo_pago, afluencia |
| [Afluencia diaria de Metrobús CDMX](https://datos.cdmx.gob.mx/dataset/afluencia-diaria-de-metrobus-cdmx) | `afluenciamb_desglosado_10_2026.csv` (1.4 MB) | 29,820 | fecha, mes, anio, linea, tipo_pago, afluencia |

Los CSV no se suben al repositorio; `scripts/descargar.sh` los baja de las mismas URL.

## Modelo: una constelación de hechos

![Modelo del almacén](docs/img/modelo-estrella.png)

Fuente editable: [`docs/modelo-estrella.mmd`](docs/modelo-estrella.mmd) (Mermaid) · [SVG](docs/modelo-estrella.svg) · DDL: [`db/01_esquema.sql`](db/01_esquema.sql).

Las dos fuentes no tienen el mismo detalle: el Metro reporta cada estación y el Metrobús solo cada línea. Por eso hay **dos tablas de hechos que comparten dimensiones** (fecha, línea y tipo de pago):

- **`fact_afluencia_estacion`**: grano *un día, una estación del Metro, un tipo de pago*. Es el detalle de la fuente.
- **`fact_afluencia_linea`**: grano *un día, una línea, un tipo de pago*. Para el Metrobús es el dato de la fuente; para el Metro es la suma de sus estaciones (`origen = 'suma de estaciones'`). Así se comparan los dos sistemas al mismo nivel.

Decisiones del diseño:

- **La estación depende de la línea.** Las estaciones de correspondencia, como Pantitlán, aparecen una vez por línea, igual que en la fuente, y `es_correspondencia` las marca. Así la suma por línea no cuenta a nadie dos veces.
- **Jerarquía sistema → línea → estación** en dimensiones separadas (copo de nieve ligero). Cada línea guarda a qué sistema pertenece y cada estación a qué línea.
- **`dim_fecha`** tiene un renglón por día del periodo, con trimestre, día de la semana y fin de semana, para agrupar sin funciones de fecha.
- **`mv_cubo_mensual`** es un cubo `GROUP BY CUBE (sistema, año, mes, tipo de pago)` precalculado. Se refresca al final del ETL.

## ETL

Los pasos están en [`etl/`](etl/) y [`scripts/etl.sh`](scripts/etl.sh) los corre en orden dentro del contenedor:

1. **Extracción** ([`01_extraccion.sql`](etl/01_extraccion.sql)): `COPY` de los dos CSV, tal como vienen, al esquema `stg`.
2. **Limpieza** ([`02_limpieza.sql`](etl/02_limpieza.sql)): arregla los problemas de la fuente y registra cada uno en `stg.bitacora_calidad`. Si después de limpiar quedara un hecho repetido, el ETL se detiene.
3. **Dimensiones** ([`03_dimensiones.sql`](etl/03_dimensiones.sql)): calendario, sistemas, líneas, estaciones y tipos de pago.
4. **Hechos** ([`04_hechos.sql`](etl/04_hechos.sql)): carga las dos tablas de hechos y refresca el cubo.
5. **Verificación** ([`05_verificacion.sql`](etl/05_verificacion.sql)): compara contra los CSV crudos; si una comprobación no cuadra, termina con error.

Problemas de calidad que encontramos en la fuente:

| Sistema | Problema | Renglones | Qué hace el ETL |
| :-- | :-- | --: | :-- |
| Metro | Texto guardado dos veces como UTF-8 («LÃ­nea 1») | 738,651 | Lo decodifica otra vez |
| Metro | La línea viene como «Linea 1» sin acento | 730,665 | Unifica a «Línea 1» |
| Metrobús | La línea viene como «Linea 1» o «linea 1» | 6,832 | Unifica a «Línea 1» |
| Metro | Estaciones sin acento o con otras mayúsculas («Pantitlan», «Peñón viejo») | 12,795 | Usa el nombre con acentos y mayúsculas («Pantitlán», «Peñón Viejo») |
| Metrobús | Afluencias con decimales (`11876.08436`), entre el 1-Enero-2025 y el 1-Enero-2026 | 57 | Redondea y marca `es_estimado = true` |

Sin la limpieza, el Metro tendría 450 combinaciones de línea y estación en vez de 195.

## Consultas de análisis

[`sql/consultas-1-volumen.sql`](sql/consultas-1-volumen.sql) y [`sql/consultas-2-tendencias.sql`](sql/consultas-2-tendencias.sql) usan `ROLLUP`, `CUBE`, funciones de ventana (`rank`, `lag`, `first_value`) y agregados con `FILTER`. Lo que encontramos:

- **Volumen.** Del 1 de enero de 2021 al 31 de octubre de 2026 entraron 9,126 millones de pasajeros a los dos sistemas: 70 % al Metro y 30 % al Metrobús.
- **Recuperación.** De enero a octubre, el promedio diario del Metro pasó de 2.08 millones en 2021 a 3.45 millones en 2026 (+66 %). El Metrobús llegó a su máximo en 2024 (1.45 millones) y bajó un poco en 2025 y 2026.
- **Estaciones.** En 2025 las más concurridas del Metro fueron Cuatro Caminos, Constitución de 1917 e Indios Verdes, las tres en un extremo de su línea, con más de 96 mil pasajeros por día hábil.
- **Fin de semana.** En 2025, un sábado o domingo el Metro mueve el 66.5 % de lo que mueve entre semana y el Metrobús el 62.8 %.
- **Forma de pago.** El boleto del Metro pasó del 30 % de las entradas en 2021 a casi 0 % desde 2024; desde entonces casi todos entran con tarjeta. La gratuidad del Metro llegó a 18.6 % en 2025.
- **Concentración.** La Línea 1 del Metrobús lleva casi 30 % de todo su sistema; en el Metro la más usada, la Línea 2, lleva 17 %.

## Cómo correrlo

Necesitas Docker o Podman con compose, `curl` y unos 600 MB libres.

```bash
./scripts/descargar.sh          # baja los dos CSV a datos/
docker compose up -d            # PostgreSQL 16 en localhost:5450, crea el esquema
./scripts/etl.sh                # carga, limpia y verifica (≈ 1 minuto)
./scripts/consultas.sh          # corre las consultas de análisis
python3 scripts/grafica.py      # opcional: regenera docs/img/afluencia-mensual.png (matplotlib)
```

Con Podman los scripts usan `podman compose` solos; con Docker se puede forzar con `COMPOSE="docker compose"`. El ETL se puede repetir: cada paso vacía lo que carga. Para conectarte con otro cliente usa las credenciales de prueba de [`.env.example`](.env.example). Para borrar todo, incluida la base: `docker compose down -v`.

## Evidencias

Tomadas el 14-Diciembre-2026 sobre la base local, con los CSV del corte de octubre de 2026.

<table>
  <tr>
    <td colspan="2" valign="top">
      <a href="docs/img/01-etl.png"><img src="docs/img/01-etl.png" alt="Corrida del ETL"></a>
      <p><b>1 · El ETL completo</b><br>
      <sub>Los cinco pasos en orden: los renglones crudos, la bitácora de calidad con lo que se arregló, las dimensiones, los hechos y las 8 comprobaciones contra los CSV, todas con ✔.</sub></p>
    </td>
  </tr>
  <tr>
    <td colspan="2" valign="top">
      <a href="docs/img/02-tablas.png"><img src="docs/img/02-tablas.png" alt="Tablas del almacén"></a>
      <p><b>2 · Las tablas del almacén</b><br>
      <sub>Los esquemas <code>stg</code> y <code>dwh</code> con sus columnas, renglones contados con <code>count(*)</code> y tamaño en disco (<a href="sql/tablas.sql"><code>sql/tablas.sql</code></a>).</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/img/03-consultas-volumen.png"><img src="docs/img/03-consultas-volumen.png" alt="Consultas de volumen"></a>
      <p><b>3 · Consultas 1 a 3</b><br>
      <sub>Pasajeros por sistema y año con <code>ROLLUP</code>, las 10 estaciones del Metro más concurridas de 2025 y el promedio entre semana contra fin de semana.</sub></p>
    </td>
    <td width="50%" valign="top">
      <a href="docs/img/04-consultas-tendencias.png"><img src="docs/img/04-consultas-tendencias.png" alt="Consultas de tendencias"></a>
      <p><b>4 · Consultas 4 a 7</b><br>
      <sub>Participación de cada tipo de pago, recuperación contra 2021 con <code>lag</code> y <code>first_value</code>, las líneas con más peso y los cortes de 2025 del cubo.</sub></p>
    </td>
  </tr>
</table>

## Estructura

```
compose.yml               PostgreSQL 16.4 (alpine) con el esquema y los volúmenes
db/01_esquema.sql         esquemas stg y dwh: preparación, dimensiones y hechos
db/02_vistas.sql          vistas de análisis y el cubo materializado
etl/01…05_*.sql           extracción, limpieza, dimensiones, hechos y verificación
sql/consultas-*.sql       consultas de análisis
sql/tablas.sql            inventario de tablas con renglones y tamaño
scripts/                  descargar.sh, etl.sh, consultas.sh y grafica.py
docs/                     modelo en Mermaid y SVG, imágenes y capturas
datos/                    aquí quedan los CSV descargados (no se versionan)
```

## Equipo

Grupo 3CV4 · Sistema-Comandas-Damas-Hernandez

- Damas Garnica Adrian · [@Actronix09](https://github.com/Actronix09)
- Hernandez Barrios Samuel Rodrigo · [@Samuel-Hdzx07](https://github.com/Samuel-Hdzx07)
