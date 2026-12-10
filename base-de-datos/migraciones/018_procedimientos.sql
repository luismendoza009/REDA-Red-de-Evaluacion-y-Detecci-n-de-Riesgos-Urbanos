-- =============================================================================
-- 018_procedimientos.sql — Procedimientos almacenados del negocio (Entrega 3)
--
-- Cuatro procedimientos que se ejecutan con CALL. Todos siguen las mismas reglas:
--   1. Comprueban que exista lo que reciben (reporte, caso, abogado, usuario...) y, si no,
--      fallan con RAISE EXCEPTION y un mensaje que dice qué falta y qué hacer.
--   2. Ningún parámetro se llama como una columna: todos empiezan por p_ (si el parámetro
--      se llamara id_caso, dentro de un UPDATE ... WHERE id_caso = id_caso PostgreSQL no sabría
--      si es la columna o el parámetro y daría "column reference is ambiguous").
--   3. Todo el procedimiento corre dentro de la transacción de quien lo llama: si algo
--      falla a la mitad, no queda nada guardado (ver sql/pruebas/transacciones.sql).
--
-- Por qué procedimientos y no funciones: hacen varias escrituras (INSERT + UPDATE) y no
-- devuelven una consulta; se invocan con CALL. Las funciones se usan para calcular o para
-- los disparadores (migración 019).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- P1. sp_cambiar_estado_reporte: un operador mueve un reporte a otro estado.
--     Solo inserta el historial; el disparador trg_historial_sincroniza_estado (019)
--     actualiza reportes.id_estado. Así el estado actual y el historial no se desincronizan (D10).
--     Transiciones permitidas = las mismas de NombreEstado.java.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_cambiar_estado_reporte(
    p_id_reporte     INT,
    p_estado_nuevo   VARCHAR,
    p_id_usuario     INT,
    p_observacion    TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_estado_actual_id   INT;
    v_estado_actual      VARCHAR;
    v_estado_nuevo_id    INT;
    v_rol                VARCHAR;
    v_activo             BOOLEAN;
BEGIN
    -- 1.º se bloquea SOLO la fila del reporte (dos operadores no lo cambian a la vez); 2.º, ya con el
    -- candado, se lee su estado. Separarlas es necesario: con FOR UPDATE y un JOIN en la misma
    -- sentencia, si otra sesión cambió el estado mientras esperábamos, PostgreSQL re-evalúa mal el JOIN
    -- y devuelve 0 filas (error "no existe" falso). Se descubrió con la prueba de dos sesiones.
    PERFORM 1 FROM reportes WHERE id_reporte = p_id_reporte FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El reporte % no existe. Revise el número en la bandeja del operador.', p_id_reporte;
    END IF;
    SELECT r.id_estado, e.nombre
      INTO v_estado_actual_id, v_estado_actual
      FROM reportes r
      JOIN estados e ON e.id_estado = r.id_estado
     WHERE r.id_reporte = p_id_reporte;

    SELECT id_estado INTO v_estado_nuevo_id FROM estados WHERE nombre = p_estado_nuevo;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El estado "%" no existe. Estados válidos: Pendiente, En revisión, Validado, En proceso, Solucionado, Rechazado.', p_estado_nuevo;
    END IF;

    SELECT ro.nombre, u.activo INTO v_rol, v_activo
      FROM usuarios u JOIN roles ro ON ro.id_rol = u.id_rol
     WHERE u.id_usuario = p_id_usuario;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El usuario % no existe.', p_id_usuario;
    END IF;
    IF NOT v_activo OR v_rol NOT IN ('OPERADOR', 'ADMINISTRADOR') THEN
        RAISE EXCEPTION 'El usuario % (rol %) no puede cambiar estados: solo un OPERADOR o ADMINISTRADOR activo.', p_id_usuario, v_rol;
    END IF;

    IF v_estado_actual_id = v_estado_nuevo_id THEN
        RAISE EXCEPTION 'El reporte % ya está en estado "%".', p_id_reporte, v_estado_actual;
    END IF;

    -- máquina de estados: PENDIENTE -> EN REVISIÓN | RECHAZADO; EN REVISIÓN -> VALIDADO | RECHAZADO;
    -- VALIDADO -> EN PROCESO; EN PROCESO -> SOLUCIONADO; RECHAZADO -> EN REVISIÓN; SOLUCIONADO es final.
    IF NOT ((v_estado_actual, p_estado_nuevo) IN (
            ('Pendiente',   'En revisión'), ('Pendiente',   'Rechazado'),
            ('En revisión', 'Validado'),    ('En revisión', 'Rechazado'),
            ('Validado',    'En proceso'),  ('En proceso',  'Solucionado'),
            ('Rechazado',   'En revisión'))) THEN
        RAISE EXCEPTION 'Transición no permitida: de "%" no se puede pasar a "%".', v_estado_actual, p_estado_nuevo;
    END IF;

    INSERT INTO historial_estados (id_reporte, id_estado_anterior, id_estado_nuevo, id_usuario, fecha_cambio, observacion)
    VALUES (p_id_reporte, v_estado_actual_id, v_estado_nuevo_id, p_id_usuario,
            (now() AT TIME ZONE 'America/Bogota')::date, p_observacion);
END;
$$;
COMMENT ON PROCEDURE sp_cambiar_estado_reporte(INT, VARCHAR, INT, TEXT) IS
    'Cambia el estado de un reporte (solo operador/administrador, solo transiciones válidas) y deja el historial. CALL sp_cambiar_estado_reporte(id_reporte, ''Validado'', id_usuario, ''motivo'').';

-- -----------------------------------------------------------------------------
-- P2. sp_postular_abogado: un abogado verificado se postula a un caso remitido.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_postular_abogado(
    p_id_caso     INT,
    p_id_abogado  INT,
    p_mensaje     TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_estado_caso  VARCHAR;
    v_activo       BOOLEAN;
BEGIN
    SELECT ec.nombre INTO v_estado_caso
      FROM casos c JOIN estados_caso ec ON ec.id_estado_caso = c.id_estado_caso
     WHERE c.id_caso = p_id_caso;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El caso % no existe.', p_id_caso;
    END IF;

    SELECT activo INTO v_activo FROM abogados WHERE id_abogado = p_id_abogado;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El abogado % no existe.', p_id_abogado;
    END IF;
    IF NOT v_activo THEN
        RAISE EXCEPTION 'El abogado % está pendiente de verificación de la tarjeta profesional: no puede postularse.', p_id_abogado;
    END IF;

    IF v_estado_caso <> 'Remitido' THEN
        RAISE EXCEPTION 'El caso % está en estado "%": solo se postula a casos "Remitido".', p_id_caso, v_estado_caso;
    END IF;

    IF EXISTS (SELECT 1 FROM postulaciones WHERE id_caso = p_id_caso AND id_abogado = p_id_abogado) THEN
        RAISE EXCEPTION 'El abogado % ya se postuló al caso %.', p_id_abogado, p_id_caso;
    END IF;

    INSERT INTO postulaciones (id_caso, id_abogado, mensaje, estado, fecha_postulacion)
    VALUES (p_id_caso, p_id_abogado, p_mensaje, 'PENDIENTE', (now() AT TIME ZONE 'America/Bogota')::date);
END;
$$;
COMMENT ON PROCEDURE sp_postular_abogado(INT, INT, TEXT) IS
    'Un abogado activo se postula a un caso Remitido (una sola vez). El mensaje exige 20+ caracteres (CHECK de la tabla).';

-- -----------------------------------------------------------------------------
-- P3. sp_elegir_abogado: el ciudadano elige al abogado de su caso. Es la operación más
--     delicada del negocio: toca 4 tablas y es la que cobra. Reproduce Caso.elegir() de Java:
--       a) la postulación elegida pasa a ELEGIDA y las demás pendientes a NO_ELEGIDA
--       b) se crea la remisión ACEPTADA con la tarifa (D13: 200 000 con lesión, 120 000 solo material)
--       c) el caso pasa a "Aceptado por abogado" (el consentimiento ya quedó al remitir el caso, D24)
--     FOR UPDATE sobre el caso: si dos sesiones eligen a la vez, la segunda ESPERA y luego
--     ve el caso ya aceptado y falla con un mensaje claro (sin el candado fallaría con el
--     error técnico del índice único uq_postulaciones_una_elegida). Ver sql/pruebas/aislamiento_*.sql
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_elegir_abogado(
    p_id_caso       INT,
    p_id_abogado    INT,
    p_id_ciudadano  INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_estado_caso   VARCHAR;
    v_autor         INT;
    v_tipo_dano     VARCHAR;
    v_hoy           DATE := (now() AT TIME ZONE 'America/Bogota')::date;
    v_valor         NUMERIC(12,2);
    v_estado_nuevo  INT;
BEGIN
    -- Candado sobre la fila del caso: serializa las elecciones del mismo caso. Va en una sentencia
    -- aparte de la lectura (ver la nota en sp_cambiar_estado_reporte): al despertar, la lectura
    -- siguiente ya ve el estado que dejó la sesión que ganó.
    PERFORM 1 FROM casos WHERE id_caso = p_id_caso FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El caso % no existe.', p_id_caso;
    END IF;
    SELECT ec.nombre, r.id_usuario, i.tipo_dano
      INTO v_estado_caso, v_autor, v_tipo_dano
      FROM casos c
      JOIN estados_caso ec ON ec.id_estado_caso = c.id_estado_caso
      JOIN incidentes i    ON i.id_incidente    = c.id_incidente
      JOIN reportes r      ON r.id_reporte      = i.id_reporte
     WHERE c.id_caso = p_id_caso;

    IF NOT EXISTS (SELECT 1 FROM abogados WHERE id_abogado = p_id_abogado) THEN
        RAISE EXCEPTION 'El abogado % no existe.', p_id_abogado;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM usuarios WHERE id_usuario = p_id_ciudadano) THEN
        RAISE EXCEPTION 'El usuario % no existe.', p_id_ciudadano;
    END IF;

    IF v_autor <> p_id_ciudadano THEN
        RAISE EXCEPTION 'Solo el ciudadano dueño del caso % puede elegir abogado.', p_id_caso;
    END IF;
    IF v_estado_caso <> 'Remitido' THEN
        RAISE EXCEPTION 'El caso % ya no está disponible (estado "%"): ya tiene abogado o está cerrado.', p_id_caso, v_estado_caso;
    END IF;

    UPDATE postulaciones
       SET estado = 'ELEGIDA', fecha_resolucion = GREATEST(v_hoy, fecha_postulacion)
     WHERE id_caso = p_id_caso AND id_abogado = p_id_abogado AND estado = 'PENDIENTE';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El abogado % no tiene una postulación pendiente en el caso %.', p_id_abogado, p_id_caso;
    END IF;

    UPDATE postulaciones
       SET estado = 'NO_ELEGIDA', fecha_resolucion = GREATEST(v_hoy, fecha_postulacion)
     WHERE id_caso = p_id_caso AND estado = 'PENDIENTE';

    v_valor := CASE WHEN v_tipo_dano IN ('LESION', 'AMBOS') THEN 200000 ELSE 120000 END;
    INSERT INTO remisiones (id_caso, id_abogado, fecha_envio, estado_remision, fecha_respuesta, valor_cobrado)
    VALUES (p_id_caso, p_id_abogado, v_hoy, 'ACEPTADA', v_hoy, v_valor);

    SELECT id_estado_caso INTO v_estado_nuevo FROM estados_caso WHERE nombre = 'Aceptado por abogado';
    UPDATE casos SET id_estado_caso = v_estado_nuevo WHERE id_caso = p_id_caso;
END;
$$;
COMMENT ON PROCEDURE sp_elegir_abogado(INT, INT, INT) IS
    'El ciudadano dueño del caso elige a un abogado postulado: resuelve postulaciones, crea la remisión ACEPTADA con su tarifa y pasa el caso a "Aceptado por abogado". Usa FOR UPDATE contra elecciones simultáneas.';

-- -----------------------------------------------------------------------------
-- P4. sp_registrar_calificacion: el ciudadano califica (1 a 5) al abogado de su caso cerrado.
--     El abogado calificado se toma de la remisión aceptada: el ciudadano no lo escribe, así
--     no puede calificar a otro (E6 de la auditoría de normalización). El disparador
--     trg_calificaciones_validar (019) repite la regla por si alguien inserta sin pasar por aquí.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_registrar_calificacion(
    p_id_caso       INT,
    p_id_ciudadano  INT,
    p_puntaje       INT,
    p_comentario    TEXT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_estado_caso  VARCHAR;
    v_autor        INT;
    v_abogado      INT;
BEGIN
    SELECT ec.nombre, r.id_usuario
      INTO v_estado_caso, v_autor
      FROM casos c
      JOIN estados_caso ec ON ec.id_estado_caso = c.id_estado_caso
      JOIN incidentes i    ON i.id_incidente    = c.id_incidente
      JOIN reportes r      ON r.id_reporte      = i.id_reporte
     WHERE c.id_caso = p_id_caso;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El caso % no existe.', p_id_caso;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM usuarios WHERE id_usuario = p_id_ciudadano) THEN
        RAISE EXCEPTION 'El usuario % no existe.', p_id_ciudadano;
    END IF;
    IF v_autor <> p_id_ciudadano THEN
        RAISE EXCEPTION 'Solo el ciudadano dueño del caso % puede calificar a su abogado.', p_id_caso;
    END IF;
    IF v_estado_caso <> 'Cerrado' THEN
        RAISE EXCEPTION 'El caso % está en estado "%": solo se califica cuando el caso está "Cerrado".', p_id_caso, v_estado_caso;
    END IF;
    IF p_puntaje IS NULL OR p_puntaje NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'El puntaje debe estar entre 1 y 5 (se recibió %).', p_puntaje;
    END IF;
    IF EXISTS (SELECT 1 FROM calificaciones WHERE id_caso = p_id_caso) THEN
        RAISE EXCEPTION 'El caso % ya fue calificado: solo se permite una calificación por caso.', p_id_caso;
    END IF;

    SELECT id_abogado INTO v_abogado
      FROM remisiones WHERE id_caso = p_id_caso AND estado_remision = 'ACEPTADA';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El caso % no tiene un abogado aceptado al que calificar.', p_id_caso;
    END IF;

    INSERT INTO calificaciones (id_caso, id_abogado, puntaje, comentario, fecha)
    VALUES (p_id_caso, v_abogado, p_puntaje, p_comentario, (now() AT TIME ZONE 'America/Bogota')::date);
END;
$$;
COMMENT ON PROCEDURE sp_registrar_calificacion(INT, INT, INT, TEXT) IS
    'El ciudadano dueño de un caso Cerrado califica (1-5) al abogado de la remisión aceptada. Una sola vez por caso.';
