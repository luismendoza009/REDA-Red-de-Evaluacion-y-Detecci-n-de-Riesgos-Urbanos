-- =============================================================================
-- probar_procedimientos_disparadores.sql — Pruebas automáticas de la Entrega 3
-- Cada bloque llama un procedimiento o provoca un disparador y comprueba el resultado.
-- Si algo no ocurre como se espera lanza 'FALLA: ...' y el script se detiene.
-- Todo corre en una transacción que se deshace al final: no deja datos.
-- Ejecutar (con semilla cargada): psql -d reda -v ON_ERROR_STOP=1 -f sql/pruebas/probar_procedimientos_disparadores.sql
-- =============================================================================
BEGIN;

-- Ejecuta una sentencia que DEBE fallar con un mensaje que contenga cierto texto.
CREATE FUNCTION pg_temp.debe_fallar_con(descripcion TEXT, fragmento TEXT, sentencia TEXT) RETURNS TEXT AS $$
DECLARE msg TEXT;
BEGIN
    BEGIN
        EXECUTE sentencia;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS msg = MESSAGE_TEXT;
        IF position(fragmento IN msg) = 0 THEN
            RAISE EXCEPTION 'FALLA: % falló con otro mensaje: [%] (se esperaba que contuviera [%])', descripcion, msg, fragmento;
        END IF;
        RETURN 'OK  ' || descripcion || '  ->  ' || msg;
    END;
    RAISE EXCEPTION 'FALLA: se aceptó lo que debía rechazarse: %', descripcion;
END;
$$ LANGUAGE plpgsql;

CREATE FUNCTION pg_temp.afirmar(descripcion TEXT, condicion BOOLEAN) RETURNS TEXT AS $$
BEGIN
    IF condicion IS NOT TRUE THEN RAISE EXCEPTION 'FALLA: %', descripcion; END IF;
    RETURN 'OK  ' || descripcion;
END;
$$ LANGUAGE plpgsql;

-- Datos de trabajo tomados de la semilla
SELECT (SELECT min(id_reporte) FROM reportes r JOIN estados e USING (id_estado) WHERE e.nombre = 'Pendiente')       AS rep_pendiente,
       (SELECT min(id_usuario) FROM usuarios u JOIN roles ro USING (id_rol) WHERE ro.nombre = 'OPERADOR' AND u.activo) AS operador,
       (SELECT min(id_usuario) FROM usuarios u JOIN roles ro USING (id_rol) WHERE ro.nombre = 'CIUDADANO')            AS ciudadano
\gset
SELECT c.id_caso AS caso_remitido, r.id_usuario AS dueno_caso
  FROM casos c JOIN estados_caso ec USING (id_estado_caso)
  JOIN incidentes i USING (id_incidente) JOIN reportes r USING (id_reporte)
 WHERE ec.nombre = 'Remitido' ORDER BY c.id_caso LIMIT 1
\gset
SELECT po.id_abogado AS abogado_postulado FROM postulaciones po
 WHERE po.id_caso = :caso_remitido AND po.estado = 'PENDIENTE' ORDER BY po.id_abogado LIMIT 1
\gset
SELECT c.id_caso AS caso_cerrado,
       (SELECT r.id_usuario FROM incidentes i JOIN reportes r USING (id_reporte) WHERE i.id_incidente = c.id_incidente) AS dueno_cerrado
  FROM casos c JOIN estados_caso ec USING (id_estado_caso)
 WHERE ec.nombre = 'Cerrado' ORDER BY c.id_caso LIMIT 1
\gset

SELECT (SELECT min(id_abogado) FROM abogados WHERE NOT activo) AS abogado_inactivo,
       (SELECT min(id_abogado) FROM abogados a WHERE a.activo AND NOT EXISTS (SELECT 1 FROM postulaciones p WHERE p.id_caso = :caso_remitido AND p.id_abogado = a.id_abogado)) AS abogado_sin_postular
\gset

\echo '--- P1 sp_cambiar_estado_reporte'
SELECT pg_temp.debe_fallar_con('reporte inexistente', 'no existe', 'CALL sp_cambiar_estado_reporte(999999, ''Validado'', ' || :operador || ')');
SELECT pg_temp.debe_fallar_con('estado inexistente', 'no existe', 'CALL sp_cambiar_estado_reporte(' || :rep_pendiente || ', ''Volando'', ' || :operador || ')');
SELECT pg_temp.debe_fallar_con('usuario inexistente', 'no existe', 'CALL sp_cambiar_estado_reporte(' || :rep_pendiente || ', ''En revisión'', 999999)');
SELECT pg_temp.debe_fallar_con('un ciudadano no cambia estados', 'no puede cambiar estados', 'CALL sp_cambiar_estado_reporte(' || :rep_pendiente || ', ''En revisión'', ' || :ciudadano || ')');
SELECT pg_temp.debe_fallar_con('transición saltada Pendiente -> Solucionado', 'Transición no permitida', 'CALL sp_cambiar_estado_reporte(' || :rep_pendiente || ', ''Solucionado'', ' || :operador || ')');
SELECT pg_temp.debe_fallar_con('mismo estado', 'ya está en estado', 'CALL sp_cambiar_estado_reporte(' || :rep_pendiente || ', ''Pendiente'', ' || :operador || ')');
CALL sp_cambiar_estado_reporte(:rep_pendiente, 'En revisión', :operador, 'Prueba automática');
SELECT pg_temp.afirmar('el historial recibió el cambio',
       (SELECT count(*) FROM historial_estados WHERE id_reporte = :rep_pendiente AND observacion = 'Prueba automática') = 1);
SELECT pg_temp.afirmar('T2: el disparador actualizó reportes.id_estado',
       (SELECT e.nombre FROM reportes r JOIN estados e USING (id_estado) WHERE r.id_reporte = :rep_pendiente) = 'En revisión');

\echo '--- P2 sp_postular_abogado'
SELECT pg_temp.debe_fallar_con('caso inexistente', 'no existe', 'CALL sp_postular_abogado(999999, 1, ''Quiero llevar este caso con dedicación completa'')');
SELECT pg_temp.debe_fallar_con('abogado inexistente', 'no existe', 'CALL sp_postular_abogado(' || :caso_remitido || ', 999999, ''Quiero llevar este caso con dedicación completa'')');
SELECT pg_temp.debe_fallar_con('abogado sin verificar', 'pendiente de verificación', 'CALL sp_postular_abogado(' || :caso_remitido || ', ' || :abogado_inactivo || ', ''Quiero llevar este caso con dedicación completa'')');
SELECT pg_temp.debe_fallar_con('caso que no está Remitido', 'solo se postula a casos', 'CALL sp_postular_abogado(' || :caso_cerrado || ', 1, ''Quiero llevar este caso con dedicación completa'')');
SELECT pg_temp.debe_fallar_con('postulación repetida', 'ya se postuló', 'CALL sp_postular_abogado(' || :caso_remitido || ', ' || :abogado_postulado || ', ''Quiero llevar este caso con dedicación completa'')');

\echo '--- P3 sp_elegir_abogado'
SELECT pg_temp.debe_fallar_con('caso inexistente', 'no existe', 'CALL sp_elegir_abogado(999999, 1, 1)');
SELECT pg_temp.debe_fallar_con('abogado inexistente', 'no existe', 'CALL sp_elegir_abogado(' || :caso_remitido || ', 999999, ' || :dueno_caso || ')');
SELECT pg_temp.debe_fallar_con('quien elige no es el dueño', 'dueño del caso', 'CALL sp_elegir_abogado(' || :caso_remitido || ', ' || :abogado_postulado || ', ' || :operador || ')');
SELECT pg_temp.debe_fallar_con('caso ya cerrado', 'ya no está disponible', 'CALL sp_elegir_abogado(' || :caso_cerrado || ', 1, ' || :dueno_cerrado || ')');
SELECT pg_temp.debe_fallar_con('abogado que no se postuló', 'no tiene una postulación pendiente',
       'CALL sp_elegir_abogado(' || :caso_remitido || ', ' || :abogado_sin_postular || ', ' || :dueno_caso || ')');
CALL sp_elegir_abogado(:caso_remitido, :abogado_postulado, :dueno_caso);
SELECT pg_temp.afirmar('una postulación ELEGIDA y ninguna pendiente',
       (SELECT count(*) FILTER (WHERE estado = 'ELEGIDA') = 1 AND count(*) FILTER (WHERE estado = 'PENDIENTE') = 0
          FROM postulaciones WHERE id_caso = :caso_remitido));
SELECT pg_temp.afirmar('se creó la remisión ACEPTADA con tarifa',
       (SELECT count(*) = 1 AND bool_and(valor_cobrado IN (120000, 200000)) FROM remisiones
         WHERE id_caso = :caso_remitido AND id_abogado = :abogado_postulado AND estado_remision = 'ACEPTADA'));
SELECT pg_temp.afirmar('el caso quedó "Aceptado por abogado" (el consentimiento ya existía)',
       (SELECT ec.nombre = 'Aceptado por abogado' AND c.fecha_consentimiento IS NOT NULL
          FROM casos c JOIN estados_caso ec USING (id_estado_caso) WHERE c.id_caso = :caso_remitido));
SELECT pg_temp.afirmar('T3: la bitácora registró la remisión y el cambio de estado del caso',
       (SELECT count(*) FROM auditoria
         WHERE (tabla = 'remisiones' AND operacion = 'INSERT'
                AND id_registro = (SELECT id_remision FROM remisiones WHERE id_caso = :caso_remitido AND estado_remision = 'ACEPTADA'))
            OR (tabla = 'casos' AND operacion = 'UPDATE' AND id_registro = :caso_remitido)) = 2);

\echo '--- P4 sp_registrar_calificacion'
SELECT pg_temp.debe_fallar_con('caso inexistente', 'no existe', 'CALL sp_registrar_calificacion(999999, 1, 5)');
SELECT pg_temp.debe_fallar_con('caso aún no cerrado', 'solo se califica cuando el caso está "Cerrado"', 'CALL sp_registrar_calificacion(' || :caso_remitido || ', ' || :dueno_caso || ', 5)');
SELECT pg_temp.debe_fallar_con('puntaje fuera de rango', 'entre 1 y 5', 'CALL sp_registrar_calificacion(' || :caso_cerrado || ', ' || :dueno_cerrado || ', 9)');
SELECT pg_temp.debe_fallar_con('caso ya calificado', 'ya fue calificado', 'CALL sp_registrar_calificacion(' || :caso_cerrado || ', ' || :dueno_cerrado || ', 5)');

\echo '--- T1 BEFORE por fila (calificaciones): inserción directa que viola la regla'
SELECT pg_temp.debe_fallar_con('calificar un caso que no está cerrado', 'debe estar "Cerrado"',
       'INSERT INTO calificaciones (id_caso, id_abogado, puntaje) VALUES (' || :caso_remitido || ', ' || :abogado_postulado || ', 4)');
SELECT pg_temp.debe_fallar_con('calificar a un abogado que no es el del caso', 'no es el abogado aceptado',
       'UPDATE calificaciones SET id_abogado = (SELECT min(id_abogado) FROM abogados WHERE id_abogado <> (SELECT id_abogado FROM calificaciones WHERE id_caso = ' || :caso_cerrado || ')) WHERE id_caso = ' || :caso_cerrado);

\echo '--- T4 BEFORE por sentencia: la bitácora no se toca'
SELECT pg_temp.debe_fallar_con('UPDATE sobre la bitácora', 'solo lectura', 'UPDATE auditoria SET tabla = ''x''');
SELECT pg_temp.debe_fallar_con('DELETE sobre la bitácora', 'solo lectura', 'DELETE FROM auditoria');
SELECT pg_temp.debe_fallar_con('TRUNCATE sobre la bitácora', 'solo lectura', 'TRUNCATE auditoria');

\echo '--- T5 constraint trigger aplazado: los pesos suman 1 (el chequeo espera al COMMIT)'
INSERT INTO versiones_indice (nombre_indice, numero_version, descripcion) VALUES ('IVC', 99, 'prueba de pesos');
SELECT id_version AS version_prueba FROM versiones_indice WHERE nombre_indice = 'IVC' AND numero_version = 99
\gset
INSERT INTO parametros_indice (id_version, variable, peso, descripcion) VALUES (:version_prueba, 'variable_a', 0.4, 'Primera variable de la prueba de pesos');
SELECT pg_temp.afirmar('con la suma en 0.4 el INSERT NO falla: el chequeo está aplazado', true);
DO $$
BEGIN
    SET CONSTRAINTS trg_pesos_suman_uno IMMEDIATE;      -- equivale a "llegó el COMMIT": ahora sí se revisa
    RAISE EXCEPTION 'FALLA: se aceptó una versión cuyos pesos suman 0.4';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK  pesos que suman 0.4 rechazados al revisar: %', SQLERRM;
END $$;
INSERT INTO parametros_indice (id_version, variable, peso, descripcion) VALUES (:version_prueba, 'variable_b', 0.6, 'Segunda variable de la prueba de pesos');
SET CONSTRAINTS trg_pesos_suman_uno IMMEDIATE;          -- 0.4 + 0.6 = 1: pasa
SELECT pg_temp.afirmar('con 0.4 + 0.6 la revisión pasa', true);

ROLLBACK;
\echo 'TODAS LAS PRUEBAS DE LA ENTREGA 3 PASARON (la transacción se deshizo: no queda nada).'
