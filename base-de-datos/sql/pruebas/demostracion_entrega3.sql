-- =============================================================================
-- demostracion_entrega3.sql — Guion corto para la sustentación (Entrega 3)
-- Enseña, en este orden: (1) un procedimiento fallando, (2) un disparador actuando,
-- (3) una transacción deshecha. Se puede repetir: no deja datos (todo termina en ROLLBACK).
-- Ejecutar (con semilla): psql -d reda -f sql/pruebas/demostracion_entrega3.sql
-- SIN -v ON_ERROR_STOP: los ERROR que aparecen son los que hay que enseñar.
-- =============================================================================
\set ON_ERROR_STOP off
\pset pager off

SELECT (SELECT min(id_reporte) FROM reportes r JOIN estados e USING (id_estado) WHERE e.nombre = 'Pendiente') AS rep,
       (SELECT min(id_usuario) FROM usuarios u JOIN roles ro USING (id_rol) WHERE ro.nombre = 'OPERADOR' AND u.activo) AS operador
\gset
SELECT c.id_caso AS caso, r.id_usuario AS dueno,
       (SELECT min(p.id_abogado) FROM postulaciones p WHERE p.id_caso = c.id_caso AND p.estado = 'PENDIENTE') AS abogado
  FROM casos c JOIN estados_caso ec USING (id_estado_caso)
  JOIN incidentes i USING (id_incidente) JOIN reportes r USING (id_reporte)
 WHERE ec.nombre = 'Remitido' ORDER BY c.id_caso LIMIT 1
\gset

\echo
\echo '######## 1. UN PROCEDIMIENTO FALLANDO ########'
\echo '1a. El operador intenta saltar de Pendiente a Solucionado:'
CALL sp_cambiar_estado_reporte(:rep, 'Solucionado', :operador);
\echo '1b. Se llama con un reporte que no existe:'
CALL sp_cambiar_estado_reporte(999999, 'En revisión', :operador);
\echo '1c. Un abogado que no se postuló no puede ser elegido:'
CALL sp_elegir_abogado(:caso, 1, :dueno);
\echo '1d. Y la llamada correcta sí funciona (dentro de una transacción que luego se deshace):'
BEGIN;
CALL sp_cambiar_estado_reporte(:rep, 'En revisión', :operador, 'demostración');

\echo
\echo '######## 2. UN DISPARADOR ACTUANDO ########'
\echo '2a. T2 (AFTER por fila): el procedimiento solo insertó en historial_estados, pero reportes.id_estado ya cambió:'
SELECT r.id_reporte, e.nombre AS estado_en_reportes,
       (SELECT e2.nombre FROM historial_estados h JOIN estados e2 ON e2.id_estado = h.id_estado_nuevo
         WHERE h.id_reporte = r.id_reporte ORDER BY h.id_historial DESC LIMIT 1) AS ultimo_en_historial
FROM reportes r JOIN estados e USING (id_estado) WHERE r.id_reporte = :rep;

\echo '2b. T3 (AFTER por fila, bitácora): elegir abogado deja rastro en la tabla auditoria:'
CALL sp_elegir_abogado(:caso, :abogado, :dueno);
SELECT id_auditoria, tabla, operacion, id_registro,
       datos_anteriores ->> 'id_estado_caso' AS estado_caso_antes, datos_nuevos ->> 'id_estado_caso' AS estado_caso_despues
FROM auditoria ORDER BY id_auditoria DESC LIMIT 2;

\echo '2c. T1 (BEFORE por fila): se rechaza calificar un caso que no está cerrado:'
INSERT INTO calificaciones (id_caso, id_abogado, puntaje) VALUES (:caso, :abogado, 5);
ROLLBACK;                    -- el error anterior dejó la transacción abortada: se cierra y se deshace todo

\echo '2d. T4 (BEFORE por sentencia): nadie borra la bitácora:'
DELETE FROM auditoria;

\echo
\echo '######## 3. UNA TRANSACCIÓN DESHECHA ########'
SELECT count(*) AS remisiones_antes FROM remisiones;
BEGIN;
CALL sp_elegir_abogado(:caso, :abogado, :dueno);
SELECT count(*) AS remisiones_dentro_de_la_transaccion FROM remisiones;
ROLLBACK;
SELECT count(*) AS remisiones_despues_del_rollback FROM remisiones;
SELECT ec.nombre AS estado_del_caso_tras_el_rollback
FROM casos c JOIN estados_caso ec USING (id_estado_caso) WHERE c.id_caso = :caso;
\echo '(Todo volvió a como estaba: postulaciones, remisión, estado del caso y filas de la bitácora.)'
