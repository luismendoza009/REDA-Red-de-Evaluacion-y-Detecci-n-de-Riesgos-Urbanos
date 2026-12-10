-- =============================================================================
-- transacciones.sql — Guion de tres transacciones (Entrega 3)
--   T-A confirma (COMMIT)               -> los cambios quedan
--   T-B se deshace (ROLLBACK)           -> no queda nada; además muestra qué pasa cuando una sentencia FALLA
--   T-C usa ROLLBACK TO SAVEPOINT       -> se deshace solo una parte y el resto se confirma
-- Se puede ejecutar varias veces: al final borra sus filas de prueba (descripción 'DEMO ENTREGA 3...').
-- Ejecutar (con semilla): psql -d reda -f sql/pruebas/transacciones.sql
-- IMPORTANTE: SIN -v ON_ERROR_STOP=1, porque el guion provoca errores a propósito.
-- =============================================================================
\set ON_ERROR_STOP off
\pset pager off

SELECT (SELECT min(id_usuario) FROM usuarios u JOIN roles ro USING (id_rol) WHERE ro.nombre = 'CIUDADANO') AS ciudadano,
       (SELECT min(id_usuario) FROM usuarios u JOIN roles ro USING (id_rol) WHERE ro.nombre = 'OPERADOR' AND u.activo) AS operador,
       (SELECT id_estado FROM estados WHERE nombre = 'Pendiente') AS pendiente
\gset

\echo
\echo '=== ESTADO INICIAL: no hay filas de demostración ==='
SELECT count(*) AS reportes_demo FROM reportes WHERE descripcion LIKE 'DEMO ENTREGA 3%';

-- -----------------------------------------------------------------------------
\echo
\echo '=== T-A: TRANSACCIÓN QUE CONFIRMA (COMMIT) ==='
BEGIN;
    INSERT INTO reportes (id_usuario, id_categoria, id_zona, id_estado, tipo_reporte, descripcion, latitud, longitud)
    VALUES (:ciudadano, 1, 1, :pendiente, 'CONDICION', 'DEMO ENTREGA 3 - T-A confirma', 10.4631, -73.2532)
    RETURNING id_reporte AS rep_a
\gset
    CALL sp_cambiar_estado_reporte(:rep_a,
                                   'En revisión', :operador, 'T-A: el operador lo toma');
    \echo '--- dentro de la transacción ya se ve el reporte (solo esta sesión lo ve todavía):'
    SELECT r.id_reporte, e.nombre AS estado FROM reportes r JOIN estados e USING (id_estado) WHERE r.descripcion = 'DEMO ENTREGA 3 - T-A confirma';
COMMIT;
\echo '--- DESPUÉS DEL COMMIT: el reporte, su historial y el estado sincronizado por el disparador quedaron guardados:'
SELECT r.id_reporte, e.nombre AS estado,
       (SELECT count(*) FROM historial_estados h WHERE h.id_reporte = r.id_reporte) AS filas_historial
FROM reportes r JOIN estados e USING (id_estado) WHERE r.descripcion = 'DEMO ENTREGA 3 - T-A confirma';

-- -----------------------------------------------------------------------------
\echo
\echo '=== T-B: TRANSACCIÓN QUE SE DESHACE (ROLLBACK), con una sentencia que falla ==='
BEGIN;
    INSERT INTO reportes (id_usuario, id_categoria, id_zona, id_estado, tipo_reporte, descripcion, latitud, longitud)
    VALUES (:ciudadano, 1, 1, :pendiente, 'CONDICION', 'DEMO ENTREGA 3 - T-B se deshace', 10.4631, -73.2532)
    RETURNING id_reporte AS rep_b
\gset
    \echo '--- esta sentencia FALLA a propósito (Pendiente -> Solucionado no es una transición válida):'
    CALL sp_cambiar_estado_reporte(:rep_b,
                                   'Solucionado', :operador, 'T-B: salto inválido');
    \echo '--- tras el error la transacción queda ABORTADA: cualquier sentencia siguiente se ignora hasta el ROLLBACK:'
    SELECT count(*) FROM reportes WHERE descripcion = 'DEMO ENTREGA 3 - T-B se deshace';
ROLLBACK;
\echo '--- DESPUÉS DEL ROLLBACK: ni el reporte ni nada de lo que hizo la transacción existe (0 filas):'
SELECT count(*) AS reportes_t_b FROM reportes WHERE descripcion = 'DEMO ENTREGA 3 - T-B se deshace';

-- -----------------------------------------------------------------------------
\echo
\echo '=== T-C: TRANSACCIÓN CON ROLLBACK TO SAVEPOINT (se deshace solo una parte) ==='
BEGIN;
    INSERT INTO reportes (id_usuario, id_categoria, id_zona, id_estado, tipo_reporte, descripcion, latitud, longitud)
    VALUES (:ciudadano, 1, 1, :pendiente, 'CONDICION', 'DEMO ENTREGA 3 - T-C parte 1 (se conserva)', 10.4631, -73.2532)
    RETURNING id_reporte AS rep_c1
\gset

    SAVEPOINT despues_del_primero;
    INSERT INTO reportes (id_usuario, id_categoria, id_zona, id_estado, tipo_reporte, descripcion, latitud, longitud)
    VALUES (:ciudadano, 1, 1, :pendiente, 'CONDICION', 'DEMO ENTREGA 3 - T-C parte 2 (se descarta)', 10.4631, -73.2532)
    RETURNING id_reporte AS rep_c2
\gset
    \echo '--- esta sentencia FALLA: el operador no existe. La transacción queda abortada...'
    CALL sp_cambiar_estado_reporte(:rep_c2, 'En revisión', 999999);
    \echo '--- ...pero ROLLBACK TO SAVEPOINT la reanuda, descartando solo lo hecho DESPUÉS del savepoint (la parte 2):'
    ROLLBACK TO SAVEPOINT despues_del_primero;

    CALL sp_cambiar_estado_reporte(:rep_c1,
                                   'En revisión', :operador, 'T-C: la parte 1 sigue viva');
COMMIT;
\echo '--- DESPUÉS DEL COMMIT: queda la parte 1 (con su cambio de estado); la parte 2 y la sentencia fallida no dejaron nada:'
SELECT r.descripcion, e.nombre AS estado
FROM reportes r JOIN estados e USING (id_estado) WHERE r.descripcion LIKE 'DEMO ENTREGA 3 - T-C%' ORDER BY r.id_reporte;

-- -----------------------------------------------------------------------------
\echo
\echo '=== RESUMEN: qué sobrevivió de cada transacción ==='
SELECT substr(descripcion, 1, 28) AS demostracion, count(*) AS filas
FROM reportes WHERE descripcion LIKE 'DEMO ENTREGA 3%' GROUP BY 1 ORDER BY 1;

\echo
\echo '=== LIMPIEZA de las filas de prueba (el historial se borra en cascada) ==='
DELETE FROM reportes WHERE descripcion LIKE 'DEMO ENTREGA 3%';
SELECT count(*) AS reportes_demo_restantes FROM reportes WHERE descripcion LIKE 'DEMO ENTREGA 3%';
