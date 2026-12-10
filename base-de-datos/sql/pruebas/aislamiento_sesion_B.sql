-- =============================================================================
-- aislamiento_sesion_B.sql — Dos usuarios a la vez: SESIÓN B (Entrega 3)
-- Va con aislamiento_sesion_A.sql (léelo primero). Ejecutar en OTRA terminal:
--   psql -d reda -f sql/pruebas/aislamiento_sesion_B.sql
-- Empieza solo cuando A te lo indique (A ya debe tener el candado del caso).
-- =============================================================================
\set ON_ERROR_STOP off
\pset pager off
\set QUIET on

SELECT c.id_caso AS caso, r.id_usuario AS dueno,
       (SELECT max(p.id_abogado) FROM postulaciones p WHERE p.id_caso = c.id_caso AND p.estado = 'PENDIENTE') AS abogado_b,
       (SELECT min(id_usuario) FROM usuarios u JOIN roles ro USING (id_rol) WHERE ro.nombre = 'CIUDADANO') AS ciudadano
  FROM casos c JOIN estados_caso ec USING (id_estado_caso)
  JOIN incidentes i USING (id_incidente) JOIN reportes r USING (id_reporte)
 WHERE ec.nombre IN ('Remitido', 'Aceptado por abogado') ORDER BY (ec.nombre = 'Remitido') DESC, c.id_caso LIMIT 1
\gset

\echo '==================== B — PASO 1: intento elegir OTRO abogado del mismo caso ===================='
\echo '>>> Si A aún no ejecutó su CALL, espera; si ya lo hizo, B se quedará colgada en la siguiente línea.'
BEGIN;
CALL sp_elegir_abogado(:caso, :abogado_b, :dueno);
\echo '>>> B despertó. Como A confirmó primero, el caso ya no está disponible: B fue rechazada (ver ERROR arriba).'
ROLLBACK;

\echo
\echo '==================== B — PASO 2 ===================='
\prompt 'Cuando A esté esperando en el ESCENARIO 2a, presiona ENTER para insertar y confirmar: ' _x
INSERT INTO reportes (id_usuario, id_categoria, id_zona, id_estado, tipo_reporte, descripcion, latitud, longitud)
VALUES (:ciudadano, 1, 1, (SELECT id_estado FROM estados WHERE nombre = 'Pendiente'), 'CONDICION',
        'DEMO ENTREGA 3 - aislamiento 1', 10.4631, -73.2532);
\echo '>>> B insertó y confirmó (autocommit). Vuelve a la terminal A.'

\echo
\echo '==================== B — PASO 3 ===================='
\prompt 'Cuando A esté esperando en el ESCENARIO 2b, presiona ENTER para insertar y confirmar: ' _x
INSERT INTO reportes (id_usuario, id_categoria, id_zona, id_estado, tipo_reporte, descripcion, latitud, longitud)
VALUES (:ciudadano, 1, 1, (SELECT id_estado FROM estados WHERE nombre = 'Pendiente'), 'CONDICION',
        'DEMO ENTREGA 3 - aislamiento 2', 10.4631, -73.2532);
\echo '>>> B insertó y confirmó. Vuelve a la terminal A. Fin de B.'
