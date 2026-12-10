-- =============================================================================
-- aislamiento_sesion_A.sql — Dos usuarios a la vez: SESIÓN A (Entrega 3)
-- Se ejecuta en una terminal; aislamiento_sesion_B.sql en OTRA terminal, a la vez.
--   Terminal A:  psql -d reda -f sql/pruebas/aislamiento_sesion_A.sql
--   Terminal B:  psql -d reda -f sql/pruebas/aislamiento_sesion_B.sql
-- Los mensajes (\prompt) dicen cuándo pasar de una terminal a la otra. Sin -v ON_ERROR_STOP.
--
-- ESCENARIO 1 — dos ciudadanos/pantallas eligen abogado del MISMO caso a la vez.
--   Anomalía posible: doble elección (dos abogados quedarían aceptados).
--   Defensa 1: sp_elegir_abogado hace SELECT ... FOR UPDATE sobre el caso -> la 2.ª sesión ESPERA
--              y, al despertar, ve el caso ya aceptado y falla con un mensaje claro.
--   Defensa 2 (red de seguridad): el índice único parcial uq_postulaciones_una_elegida.
-- ESCENARIO 2 — LECTURA NO REPETIBLE / FANTASMA: A cuenta los reportes de una zona dos veces
--   dentro de la misma transacción y B inserta uno en medio.
--   READ COMMITTED (el nivel por defecto de PostgreSQL): A ve dos cifras distintas  -> anomalía.
--   REPEATABLE READ: A ve la misma cifra las dos veces  -> la anomalía queda evitada.
-- =============================================================================
\set ON_ERROR_STOP off
\pset pager off
\set QUIET on

SELECT c.id_caso AS caso, r.id_usuario AS dueno,
       (SELECT min(p.id_abogado) FROM postulaciones p WHERE p.id_caso = c.id_caso AND p.estado = 'PENDIENTE') AS abogado_a
  FROM casos c JOIN estados_caso ec USING (id_estado_caso)
  JOIN incidentes i USING (id_incidente) JOIN reportes r USING (id_reporte)
 WHERE ec.nombre = 'Remitido' ORDER BY c.id_caso LIMIT 1
\gset
\echo '==================== ESCENARIO 1: elección simultánea (caso ' :caso ', abogado A =' :abogado_a ') ===================='
SHOW transaction_isolation;

BEGIN;
CALL sp_elegir_abogado(:caso, :abogado_a, :dueno);
\echo '>>> A ya ejecutó la elección y TIENE EL CANDADO de la fila del caso, pero NO ha hecho COMMIT.'
\echo '>>> Ahora ve a la terminal B (paso 1). B quedará "colgada" esperando. Luego vuelve aquí.'
\prompt 'Cuando B esté colgada, presiona ENTER aquí para hacer COMMIT: ' _x
COMMIT;
\echo '>>> A confirmó. B debe despertar y mostrar un error claro. Estado final del caso:'
SELECT p.id_abogado, p.estado FROM postulaciones p WHERE p.id_caso = :caso ORDER BY p.id_abogado;

\echo
\echo '==================== ESCENARIO 2a: READ COMMITTED (por defecto) ===================='
BEGIN ISOLATION LEVEL READ COMMITTED;
SHOW transaction_isolation;
SELECT count(*) AS reportes_zona_1_primera_lectura FROM reportes WHERE id_zona = 1;
\echo '>>> Ve a la terminal B (paso 2): presiona ENTER allá para que B inserte un reporte y haga COMMIT. Luego vuelve.'
\prompt 'Cuando B haya confirmado, presiona ENTER aquí: ' _x
SELECT count(*) AS reportes_zona_1_segunda_lectura FROM reportes WHERE id_zona = 1;
\echo '>>> Las dos cifras DIFIEREN dentro de la misma transacción: lectura no repetible / fantasma.'
COMMIT;

\echo
\echo '==================== ESCENARIO 2b: REPEATABLE READ ===================='
BEGIN ISOLATION LEVEL REPEATABLE READ;
SHOW transaction_isolation;
SELECT count(*) AS reportes_zona_1_primera_lectura FROM reportes WHERE id_zona = 1;
\echo '>>> Ve a la terminal B (paso 3): presiona ENTER allá para que B inserte OTRO reporte y confirme. Luego vuelve.'
\prompt 'Cuando B haya confirmado, presiona ENTER aquí: ' _x
SELECT count(*) AS reportes_zona_1_segunda_lectura FROM reportes WHERE id_zona = 1;
\echo '>>> Las dos cifras son IGUALES: A trabaja con una foto (snapshot) tomada al empezar. Anomalía evitada.'
COMMIT;
SELECT count(*) AS reportes_zona_1_despues_del_commit FROM reportes WHERE id_zona = 1;

\echo
\echo '==================== LIMPIEZA: deja la demostración como estaba ===================='
DELETE FROM reportes WHERE descripcion LIKE 'DEMO ENTREGA 3 - aislamiento%';
DELETE FROM remisiones WHERE id_caso = :caso AND estado_remision = 'ACEPTADA';
UPDATE postulaciones SET estado = 'PENDIENTE', fecha_resolucion = NULL WHERE id_caso = :caso;
UPDATE casos SET id_estado_caso = (SELECT id_estado_caso FROM estados_caso WHERE nombre = 'Remitido') WHERE id_caso = :caso;
\echo 'Listo. (La bitácora conserva el rastro de la elección y de su reversión: así debe ser.)'
