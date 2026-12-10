-- =============================================================================
-- consultas_join_entrega3.sql — Consultas con JOIN pedidas por la rúbrica de la Entrega 3
--
--   Rúbrica: "Cuatro consultas o más con su pregunta del negocio escrita: una de tres tablas,
--             una externa que conserva a los que no tienen ninguno y una con la condición sobre
--             la tabla de la derecha en el ON; saben explicar sus filas."
--
--   J1  JOIN de TRES tablas ............................ reportes + categorias + zonas
--   J2  Externa que CONSERVA a los que no tienen ninguno  zonas LEFT JOIN reportes
--   J3  Condición de la tabla derecha EN EL ON ......... categorias LEFT JOIN reportes ... AND tipo = 'INCIDENTE'
--       (con su contraste: la misma condición en el WHERE pierde filas)
--   J4  Externa + condición en el ON + agregación ...... abogados LEFT JOIN remisiones ... AND estado = 'ACEPTADA'
--   J5  Autocombinación (reportes con reportes) ........ cada incidente y sus antecedentes
--
-- Cada consulta trae: la pregunta del negocio, cómo leer sus filas y cuántas filas devuelve con la
-- semilla (se comprueba al final de cada una con \echo y en documentacion/entrega3/guia_estudio_entrega3.md).
-- Ejecutar: psql -d reda -f sql/consultas/consultas_join_entrega3.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- J1. JOIN DE TRES TABLAS (INNER JOIN)
-- Pregunta del negocio: ¿cuántos reportes de condición hay por categoría de falla en cada zona de
--   la ciudad, y cuál es la gravedad percibida promedio? (Para decidir dónde pedir arreglos.)
-- Cómo leer las filas: una fila = una pareja (zona, categoría) que TIENE al menos un reporte de
--   condición. Con INNER JOIN solo aparecen parejas que existen en reportes: una zona sin reportes
--   de ese tipo no sale. Se cruzan tres tablas: reportes (los hechos) con categorias y zonas
--   (los nombres), unidas por las llaves foráneas id_categoria e id_zona.
-- -----------------------------------------------------------------------------
\echo 'J1. Reportes de condición por zona y categoría (JOIN de 3 tablas)'
SELECT z.nombre                          AS zona,
       c.nombre                          AS categoria,
       count(*)                          AS reportes,
       round(avg(r.nivel_gravedad), 2)   AS gravedad_percibida_promedio
FROM reportes   r
JOIN categorias c ON c.id_categoria = r.id_categoria
JOIN zonas      z ON z.id_zona      = r.id_zona
WHERE r.tipo_reporte = 'CONDICION'
GROUP BY z.nombre, c.nombre
ORDER BY reportes DESC, zona, categoria
LIMIT 15;

-- -----------------------------------------------------------------------------
-- J2. JOIN EXTERNO QUE CONSERVA A LOS QUE NO TIENEN NINGUNO (LEFT JOIN)
-- Pregunta del negocio: ¿cuántos reportes tiene cada zona, incluyendo las zonas donde nadie ha
--   reportado nada? (Una zona en 0 es una zona "ciega" para la plataforma: falta difusión.)
-- Cómo leer las filas: una fila = una zona (las 30, siempre). zonas está a la IZQUIERDA: el LEFT JOIN
--   conserva todas sus filas aunque no haya ningún reporte que cumpla el ON; en ese caso las columnas de
--   reportes vienen NULL y por eso se cuenta count(r.id_reporte) (que ignora NULL) y NO count(*)
--   (que contaría 1 para una zona vacía: error clásico).
-- Con un INNER JOIN la zona en 0 desaparecería: ese es el contraste que justifica el LEFT.
-- -----------------------------------------------------------------------------
\echo 'J2. Reportes por zona, incluidas las zonas sin ninguno (LEFT JOIN)'
SELECT z.nombre                   AS zona,
       z.tipo,
       count(r.id_reporte)        AS reportes
FROM zonas z
LEFT JOIN reportes r ON r.id_zona = z.id_zona
GROUP BY z.id_zona, z.nombre, z.tipo
ORDER BY reportes, z.nombre
LIMIT 8;

-- -----------------------------------------------------------------------------
-- J3. CONDICIÓN SOBRE LA TABLA DE LA DERECHA EN EL ON
-- Pregunta del negocio: ¿cuántos INCIDENTES (hechos con daño) ha tenido cada categoría de falla,
--   mostrando también las categorías que nunca han causado uno?
-- Cómo leer las filas: una fila = una categoría (las 8, siempre). La condición r.tipo_reporte = 'INCIDENTE'
--   está en el ON, junto a la de la llave: así decide QUÉ reportes se emparejan con cada categoría, pero
--   NO elimina categorías. Las que no tienen incidentes quedan con 0.
--   Si esa misma condición se pone en el WHERE (consulta J3b), PostgreSQL la aplica DESPUÉS del
--   LEFT JOIN: la fila de una categoría sin incidentes trae r.tipo_reporte NULL, el WHERE la descarta
--   y la consulta se comporta como un INNER JOIN. Resultado: 7 filas en vez de 8.
-- -----------------------------------------------------------------------------
\echo 'J3. Incidentes por categoría — condición en el ON (8 filas, incluye la categoría con 0)'
SELECT c.nombre              AS categoria,
       count(r.id_reporte)   AS incidentes
FROM categorias c
LEFT JOIN reportes r ON r.id_categoria = c.id_categoria
                    AND r.tipo_reporte = 'INCIDENTE'          -- <- condición de la tabla derecha, EN EL ON
GROUP BY c.id_categoria, c.nombre
ORDER BY incidentes DESC, c.nombre;

\echo 'J3b. CONTRASTE: la misma condición en el WHERE pierde la categoría con 0 (7 filas)'
SELECT c.nombre              AS categoria,
       count(r.id_reporte)   AS incidentes
FROM categorias c
LEFT JOIN reportes r ON r.id_categoria = c.id_categoria
WHERE r.tipo_reporte = 'INCIDENTE'                              -- <- en el WHERE: convierte el LEFT en INNER
GROUP BY c.id_categoria, c.nombre
ORDER BY incidentes DESC, c.nombre;

-- -----------------------------------------------------------------------------
-- J4. EXTERNO + CONDICIÓN EN EL ON + AGREGACIÓN
-- Pregunta del negocio: ¿cuánto ha facturado la plataforma por cada abogado (solo cuentan las
--   remisiones ACEPTADAS, es decir, las que el ciudadano eligió), incluidos los abogados que aún
--   no han sido elegidos en ningún caso?
-- Cómo leer las filas: una fila = un abogado (los 5). abogados LEFT JOIN remisiones conserva al abogado
--   sin remisiones; el filtro estado_remision = 'ACEPTADA' va en el ON para no perderlo. sum() de un
--   grupo sin filas es NULL, por eso el coalesce(..., 0). Se une usuarios (INNER) solo para el nombre.
-- -----------------------------------------------------------------------------
\echo 'J4. Facturación por abogado, incluido el que no ha sido elegido (LEFT JOIN + condición en el ON)'
SELECT a.id_abogado,
       u.nombre                                  AS abogado,
       a.activo,
       count(rm.id_remision)                     AS casos_aceptados,
       coalesce(sum(rm.valor_cobrado), 0)        AS total_facturado_cop
FROM abogados a
JOIN usuarios u ON u.id_usuario = a.id_usuario
LEFT JOIN remisiones rm ON rm.id_abogado      = a.id_abogado
                       AND rm.estado_remision = 'ACEPTADA'
GROUP BY a.id_abogado, u.nombre, a.activo
ORDER BY total_facturado_cop DESC, a.id_abogado;

-- -----------------------------------------------------------------------------
-- J5. AUTOCOMBINACIÓN (la tabla reportes se une consigo misma a través de reportes_relacionados)
-- Pregunta del negocio: ¿cuáles son los reportes ANTECEDENTE de cada incidente, de qué categoría y con
--   cuántos días de anticipación se reportaron? (Es la prueba de que "la entidad ya sabía".)
-- Cómo leer las filas: una fila = un par (incidente, antecedente). reportes aparece DOS veces con alias
--   distintos: inc (el reporte que es un incidente) y ant (el reporte que lo antecede). La tabla puente
--   reportes_relacionados dice qué antecedente pertenece a qué incidente. Un incidente sin antecedentes
--   no aparece (INNER JOIN): para listarlo también habría que usar LEFT JOIN, como en J2.
-- -----------------------------------------------------------------------------
\echo 'J5. Antecedentes de cada incidente (autocombinación de reportes)'
SELECT inc.id_reporte                         AS incidente,
       c.nombre                               AS categoria,
       ant.id_reporte                         AS antecedente,
       ant.fecha_reporte                      AS fecha_antecedente,
       (i.fecha_hecho - ant.fecha_reporte)    AS dias_de_anticipacion
FROM reportes_relacionados rr
JOIN reportes   inc ON inc.id_reporte  = rr.id_reporte
JOIN incidentes i   ON i.id_reporte    = inc.id_reporte
JOIN reportes   ant ON ant.id_reporte  = rr.id_reporte_relacionado
JOIN categorias c   ON c.id_categoria  = inc.id_categoria
WHERE rr.tipo_relacion = 'ANTECEDENTE'
ORDER BY inc.id_reporte, ant.fecha_reporte
LIMIT 12;
