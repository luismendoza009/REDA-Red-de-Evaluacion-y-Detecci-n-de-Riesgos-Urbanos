# Guía de estudio — Entrega 3 de Base de Datos I (REDA)

Esta guía sirve para **sustentar**: qué se hizo, dónde está en el repositorio (para abrirlo en VS Code), por qué se hizo así y no de otra forma, y qué preguntar y contestar. Todo lo que aquí se afirma fue ejecutado sobre una base vacía con las 19 migraciones y la semilla; la evidencia está en `documentacion/entrega3/`.

---

## 0. La rúbrica de un vistazo y dónde está cada cosa

```
Criterio de la rúbrica   Dónde está (rutas desde base-de-datos/)                    Qué buscar con Ctrl+Shift+F
-----------------------  ---------------------------------------------------------  ---------------------------
Consultas con JOIN       sql/consultas/consultas_join_entrega3.sql                  "J1." ... "J5."
                         (más el banco de la Entrega 2: banco_consultas.sql)
Normalización            documentacion/entrega2/auditoria_normalizacion.md          "FNBC", "E3"
Procedimientos (2 o +)   migraciones/018_procedimientos.sql                         "CREATE OR REPLACE PROCEDURE"
Disparadores (2 o +)     migraciones/019_auditoria_y_disparadores.sql               "CREATE TRIGGER"
Transacciones (guion)    sql/pruebas/transacciones.sql                              "SAVEPOINT", "ROLLBACK"
Sustentación (demo)      sql/pruebas/demostracion_entrega3.sql                      "######## 1."
 + aislamiento           sql/pruebas/aislamiento_sesion_A.sql / _B.sql              "ISOLATION LEVEL"
Repositorio              historial de commits, .gitignore, scripts/migrar.ps1,      "REDA_DB_CLAVE"
                         documentacion/declaracion_uso_ia.md
```

Pruebas automáticas que lo comprueban todo: `sql/pruebas/probar_procedimientos_disparadores.sql` (34 comprobaciones) y `scripts/verificar_desde_cero.ps1` (reconstruye la base desde cero y corre todas las verificaciones).

### Cómo ver todo desde Visual Studio Code

1. Abre la carpeta del repositorio (`Archivo → Abrir carpeta`).
2. **Buscar en todo el proyecto:** `Ctrl+Shift+F`. Escribe el texto de la columna de la derecha del cuadro de arriba.
3. **Ir a un archivo por nombre:** `Ctrl+P` y escribe `018_proc`, `019_audit`, `transacciones`, etc.
4. **Ver las migraciones en orden:** carpeta `base-de-datos/migraciones/` (001 a 019).
5. **Terminal integrada** (`Ctrl+ñ`), desde la carpeta `base-de-datos`:

```powershell
# Construir la base desde cero (borra y recrea 'reda'; pide la clave de postgres)
.\scripts\migrar.ps1 -Recrear -ConSemilla

# Comprobarlo todo en una base aparte (no toca 'reda')
.\scripts\verificar_desde_cero.ps1

# Entrar a la base para explorar
psql -U postgres -d reda
```

6. **Dentro de `psql`**, para "ver" lo que se creó:

```
\dt                       lista las 26 tablas
\d reportes               columnas, llaves, restricciones y disparadores de una tabla
\df                       lista funciones y procedimientos (los sp_ y fn_)
\sf sp_elegir_abogado     muestra el código de un procedimiento o función
\d historial_estados      al final aparece "Triggers:" con trg_historial_sincroniza_estado
\dv                       lista las vistas
```

7. Para correr un guion: `\i sql/pruebas/demostracion_entrega3.sql` (dentro de `psql`) o `psql -U postgres -d reda -f sql/pruebas/demostracion_entrega3.sql`.

---

## 1. Consultas con JOIN

**Rúbrica:** cuatro o más, con la pregunta del negocio escrita: una de tres tablas, una externa que conserva a los que no tienen ninguno y una con la condición sobre la tabla de la derecha en el `ON`; saber explicar las filas.

Archivo: `sql/consultas/consultas_join_entrega3.sql` (cada consulta trae su pregunta y cómo leer sus filas).

```
Consulta  Tipo                                    Tablas                          Filas con la semilla
--------  --------------------------------------  ------------------------------  --------------------
J1        INNER JOIN de TRES tablas               reportes, categorias, zonas     15 (con LIMIT 15)
J2        LEFT JOIN, conserva los sin reportes    zonas, reportes                 8 (con LIMIT; hay 30 zonas, 1 en 0)
J3        LEFT JOIN, condición en el ON           categorias, reportes            8 (la categoría "Otros" sale con 0)
J3b       CONTRASTE: misma condición en el WHERE  categorias, reportes            7 (pierde "Otros")
J4        LEFT JOIN + condición en el ON + sum    abogados, usuarios, remisiones  5 (el abogado 5 sale con 0)
J5        Autocombinación                         reportes x2, reportes_relac.,   12 (con LIMIT)
                                                  incidentes, categorias
```

**Cómo explicarlas (lo que más preguntan):**

- **INNER vs LEFT:** `INNER JOIN` solo devuelve filas que tienen pareja en las dos tablas. `LEFT JOIN` conserva **todas** las de la tabla izquierda; si no hay pareja, las columnas de la derecha vienen `NULL`.
- **Por qué `count(r.id_reporte)` y no `count(*)` en J2:** `count(*)` cuenta la fila aunque la zona no tenga reportes (daría 1); `count(columna)` ignora los `NULL` (da 0).
- **J3 contra J3b (la pregunta estrella):** una condición sobre la tabla derecha puesta en el `ON` decide *qué* filas se emparejan sin eliminar las de la izquierda. Puesta en el `WHERE` se aplica *después* del `LEFT JOIN`, descarta las filas con `NULL` y el `LEFT` se comporta como `INNER`. Por eso J3 devuelve 8 categorías y J3b solo 7.
- **J4:** el filtro `estado_remision = 'ACEPTADA'` está en el `ON` para no perder al abogado que aún no fue elegido; `coalesce(sum(...), 0)` porque la suma de un grupo vacío es `NULL`.
- **J5:** `reportes` aparece dos veces con alias (`inc` e `ant`); la tabla `reportes_relacionados` dice qué antecedente pertenece a qué incidente.
- **Dónde se usa JOIN en el sistema:** en las vistas (`v_mapa_publico`, `v_resumen_casos`, `v_reputacion_abogados`), en el banco de la Entrega 2 (C01 a C10) y dentro de los procedimientos (para saber el estado, el dueño y el tipo de daño del caso antes de actuar).

---

## 2. Normalización y dependencias funcionales

Archivo: `documentacion/entrega2/auditoria_normalizacion.md` — las **26 tablas**, cada una con sus dependencias funcionales (DF), claves candidatas y veredicto.

**Definiciones para decirlas de memoria:**

- **DF** `X → A`: el valor de X determina el de A.
- **1FN:** valores atómicos, sin listas ni grupos repetidos (fotos, testigos, cambios de estado y remisiones están en tablas propias).
- **2FN:** ningún atributo no clave depende de *una parte* de la clave.
- **3FN:** ningún atributo no clave depende de otro atributo no clave (sin transitividad).
- **FNBC (BCNF):** en toda DF no trivial, el lado izquierdo es una **superclave**.

**Resultado:** 25 de 26 tablas están en FNBC. Casos para explicar:

```
Tabla / caso          Qué pasa                                                    Por qué se dejó así
--------------------  ----------------------------------------------------------  --------------------------------
versiones_indice      Antes era una sola tabla; "vigente" dependía de PARTE de     Se separó en dos tablas: corrige
 y parametros_indice  la clave {indice, version, variable}: violación de 2FN       la 2FN (decisión D07)
incidentes (E3)       Columna constante tipo_reporte = 'INCIDENTE': la DF          Existe solo para la FK compuesta
                      (vacío) -> tipo_reporte no tiene superclave a la izquierda:  (id_reporte, tipo_reporte), que
                      queda en 3FN, no en FNBC                                     impide declarativamente colgar un
                                                                                   incidente de una condición (D04)
reportes (E1)         En el mundo real un punto (lat, lon) cae en un solo barrio:  No hay polígonos de barrios; la
                      habría {lat, lon} -> id_zona                                 zona la declara el ciudadano
reportes.id_estado    Se puede derivar del último historial (redundancia entre     Rendimiento: el estado se lee en
 (E2)                 tablas, no una DF dentro de la tabla)                        casi todas las pantallas. Ahora lo
                                                                                   sincroniza un disparador (D37)
```

**Por qué las tablas están en 3FN/FNBC (la explicación corta):** cada dato vive en un solo lugar. El nombre del rol está en `roles`, no en `usuarios`; el nombre de categoría, zona y estado, en sus catálogos, no en `reportes`; el promedio de un abogado no se guarda, se calcula en la vista `v_reputacion_abogados`; el IVC/IRU va en `calculos_indice`. Así no hay anomalías de actualización (cambiar un dato en un lugar y olvidarlo en otro).

**Tabla nueva de la Entrega 3:** `auditoria` (#26): `id_auditoria → tabla, operacion, id_registro, datos_anteriores, datos_nuevos, usuario_bd, fecha`. Una sola clave candidata → FNBC.

---

## 3. Procedimientos almacenados

Archivo: `migraciones/018_procedimientos.sql`. Se ejecutan con `CALL`.

```
Procedimiento                                 Qué hace en el negocio                    Comprueba (y falla con mensaje claro si no)
--------------------------------------------  ----------------------------------------  --------------------------------------------------
sp_cambiar_estado_reporte(p_id_reporte,       El operador mueve un reporte de estado    reporte existe, estado existe, usuario existe,
  p_estado_nuevo, p_id_usuario,               y deja el historial                       es OPERADOR/ADMIN activo, no es el mismo estado,
  p_observacion)                                                                        la transición es válida (máquina de estados)
sp_postular_abogado(p_id_caso,                Un abogado se postula a un caso           caso existe, abogado existe y está activo, caso en
  p_id_abogado, p_mensaje)                                                              "Remitido", no se postuló antes
sp_elegir_abogado(p_id_caso, p_id_abogado,    El ciudadano elige abogado: resuelve      caso existe, abogado existe, usuario existe, es el
  p_id_ciudadano)                             postulaciones, crea la remisión           dueño del caso, caso "Remitido", el abogado tiene
                                              ACEPTADA con tarifa y avanza el caso      postulación pendiente
sp_registrar_calificacion(p_id_caso,          El ciudadano califica 1 a 5 al abogado    caso existe, usuario existe, es el dueño, caso
  p_id_ciudadano, p_puntaje, p_comentario)    de su caso cerrado                        "Cerrado", puntaje 1..5, no calificado antes,
                                                                                        hay abogado aceptado
```

Ejemplos de llamada:

```sql
CALL sp_cambiar_estado_reporte(85, 'En revisión', 3, 'lo reviso hoy');
CALL sp_elegir_abogado(4, 2, 10);
```

**Por qué así (decisiones que preguntan):**

- **Parámetros con prefijo `p_`:** si el parámetro se llamara `id_caso` igual que la columna, `WHERE id_caso = id_caso` es ambiguo y PostgreSQL falla o compara mal. El prefijo lo evita (D35).
- **Procedimiento y no función:** hacen varios `INSERT/UPDATE` y no devuelven una consulta; los procedimientos se invocan con `CALL`. Las funciones se usan para los disparadores y para calcular.
- **`RAISE EXCEPTION`:** detiene el procedimiento, deshace todo lo que hizo hasta ese punto (la transacción queda abortada) y muestra un mensaje que dice *qué falta*.
- **Por qué en la base y no solo en Java:** la regla queda protegida aunque otro cliente (otra app, un script) escriba directo. Java ya tenía las mismas reglas; no se cambió.
- **`PERFORM 1 ... FOR UPDATE` aparte (D36):** hallazgo real. Con un solo `SELECT ... JOIN ... FOR UPDATE`, si otra sesión cambia el estado mientras esperamos, PostgreSQL re-evalúa mal el `JOIN` y devuelve 0 filas ("el caso no existe", falso). Se bloquea la fila primero y se lee después.

---

## 4. Disparadores (triggers)

Archivo: `migraciones/019_auditoria_y_disparadores.sql`. Cada uno tiene en el encabezado su justificación.

```
Nº  Disparador                          Cuándo     Nivel      Aplazado  Qué hace
--  ----------------------------------  ---------  ---------  --------  ----------------------------------------------
T1  trg_calificaciones_validar          BEFORE     por fila   no        RECHAZA calificar un caso no cerrado o a un
                                        INSERT/UPDATE                    abogado que no es el del caso
T2  trg_historial_sincroniza_estado     AFTER      por fila   no        copia el estado nuevo a reportes.id_estado
                                        INSERT
T3  trg_casos_bitacora /                AFTER      por fila   no        BITÁCORA: guarda antes y después en auditoria
    trg_remisiones_bitacora             INS/UPD/DEL
T4  trg_auditoria_inmutable             BEFORE     por        no        RECHAZA UPDATE, DELETE y TRUNCATE sobre la
                                        UPD/DEL/   SENTENCIA            bitácora
                                        TRUNCATE
T5  trg_pesos_suman_uno                 AFTER      por fila   SÍ        los pesos de una versión de índice suman 1
                                        (constraint trigger)  (COMMIT)
```

**Cómo justificar cada decisión (la parte que evalúan):**

- **BEFORE vs AFTER:** un `BEFORE` corre *antes* de escribir la fila, así puede **cancelarla** (por eso T1 y T4 rechazan con `RAISE EXCEPTION`). Un `AFTER` corre cuando la fila ya está escrita, así que sirve para reaccionar: sincronizar (T2) o registrar en la bitácora (T3) lo que de verdad ocurrió. Si la sentencia falla, el `AFTER` no se ejecuta y la bitácora tampoco queda.
- **Por fila (`FOR EACH ROW`) vs por sentencia (`FOR EACH STATEMENT`):** por fila cuando la regla depende de los valores de *cada fila* (`NEW`/`OLD`): la calificación de *ese* caso, el cambio de *ese* reporte. Por sentencia cuando la regla no depende de ninguna fila: T4 rechaza cualquier `UPDATE/DELETE/TRUNCATE` de la bitácora, y `TRUNCATE` solo admite disparadores por sentencia.
- **Aplazar (`DEFERRABLE INITIALLY DEFERRED`):** T5 valida una regla de **conjunto**: la *suma* de varias filas. Al insertar el primer peso (0.4) la suma todavía no es 1 y fallaría aunque al terminar sí lo sea. Aplazado, se revisa al `COMMIT`, cuando ya están todas las filas. (Los constraint triggers solo pueden ser por fila.) Los otros no se aplazan porque deben actuar al instante.
- **`RETURN NEW` / `RETURN NULL`:** en un `BEFORE` por fila hay que devolver `NEW` para que la fila se escriba; en un `AFTER` el valor se ignora.
- **Por qué solo cinco y no uno por regla:** las reglas que caben en una restricción declarativa (`CHECK`, FK compuesta, índice único parcial) **no** usan trigger: son más simples y transparentes (D04, D05). El trigger se reserva para lo que una restricción no puede expresar (reglas que miran otra tabla, bitácora, suma de filas).

---

## 5. Transacciones

Archivo: `sql/pruebas/transacciones.sql` (evidencia: `documentacion/entrega3/evidencia_transacciones.txt`).

```
Transacción  Qué hace                                              Qué queda al final
-----------  ----------------------------------------------------  ----------------------------------------------
T-A COMMIT   crea un reporte, lo pasa a "En revisión" con CALL      TODO: reporte + historial + estado sincronizado
T-B ROLLBACK crea un reporte, un CALL FALLA (transición inválida),   NADA: ni el reporte ni nada de lo hecho antes
             luego se deshace
T-C SAVEPOINT crea el reporte 1; SAVEPOINT; crea el reporte 2; un    SOLO el reporte 1 (con su cambio de estado).
              CALL FALLA; ROLLBACK TO SAVEPOINT; sigue con el 1      El reporte 2 y la sentencia fallida se descartan
```

**Qué pasa si una sentencia falla dentro de una transacción (pregunta segura):** la transacción queda **abortada**: cualquier sentencia siguiente responde *"current transaction is aborted, commands ignored until end of transaction block"* hasta que se haga `ROLLBACK` o `ROLLBACK TO SAVEPOINT`. Con `COMMIT` en un estado abortado, PostgreSQL ejecuta `ROLLBACK`. El savepoint permite descartar solo la parte fallida y seguir.

**Atomicidad:** un procedimiento se ejecuta dentro de la transacción de quien lo llama. `sp_elegir_abogado` toca cuatro tablas (postulaciones, remisiones, casos y, por los disparadores, auditoria): o quedan las cuatro o ninguna.

**ACID en una frase cada letra:** Atomicidad (todo o nada), Consistencia (las restricciones siempre se cumplen), Aislamiento (una transacción no ve a medias a otra), Durabilidad (lo confirmado sobrevive).

---

## 6. Dos usuarios a la vez: anomalías y niveles de aislamiento

Archivos: `sql/pruebas/aislamiento_sesion_A.sql` y `aislamiento_sesion_B.sql` (**dos terminales**, evidencia en `evidencia_aislamiento_sesion_A.txt` y `_B.txt`).

**Escenario 1 — doble elección de abogado.** Dos pantallas eligen abogado del mismo caso a la vez. *Anomalía posible:* dos abogados aceptados (escritura conflictiva). *Qué lo evita:* `sp_elegir_abogado` hace `FOR UPDATE` sobre el caso: la segunda sesión **espera**; al despertar ve el caso ya "Aceptado por abogado" y falla con *"El caso 4 ya no está disponible"*. Red de seguridad: el índice único parcial `uq_postulaciones_una_elegida` (solo una `ELEGIDA` por caso).

**Escenario 2 — lectura no repetible / fantasma.** A cuenta los reportes de una zona dos veces dentro de su transacción y B inserta uno en medio.

```
Nivel               Resultado en la demo                          ¿Anomalía?
------------------  --------------------------------------------  ----------
READ COMMITTED      A ve 11 y luego 12 (la misma consulta)        SÍ ocurre
REPEATABLE READ     A ve 12 y luego 12 (foto tomada al empezar)   NO ocurre
```

**Tabla de anomalías y niveles (en PostgreSQL):**

```
Anomalía                     READ COMMITTED  REPEATABLE READ  SERIALIZABLE
---------------------------  --------------  ---------------  ------------
Lectura sucia                no (nunca)      no               no
Lectura no repetible         SÍ              no               no
Lectura fantasma             SÍ              no (*)           no
Actualización perdida        SÍ (sin candado) no (error)      no (error)
Asimetría de escritura       SÍ              SÍ               no
(*) en PostgreSQL REPEATABLE READ también evita fantasmas, más que el estándar SQL.
```

- **Cuál usa REDA (D39):** el `READ COMMITTED` por defecto + `FOR UPDATE` en las operaciones críticas; `REPEATABLE READ` para lecturas que deben ser coherentes entre sí. `SERIALIZABLE` evitaría todo, pero obliga a reintentar transacciones; aquí el candado y el índice único ya cubren el único conflicto de escritura real.
- **Si te preguntan "¿qué anomalía puede pasar con dos usuarios y qué nivel la evita?":** *lectura no repetible* (dos lecturas de lo mismo dan distinto porque otro confirmó en medio) → la evita **REPEATABLE READ**. *Doble elección* → se evita con **bloqueo `FOR UPDATE`** (o `SERIALIZABLE`).
- **Por qué el procedimiento hace el bloqueo y no la aplicación:** así el candado viaja con la regla, la llame quien la llame.

---

## 7. Guion de la sustentación (10 minutos)

1. **(1 min)** Qué es REDA y el esquema (26 tablas, 19 migraciones, `README.md`).
2. **(2 min) JOIN:** abre `consultas_join_entrega3.sql`, ejecuta J3 y J3b y explica por qué 8 contra 7.
3. **(1 min) Normalización:** muestra la tabla de `auditoria_normalizacion.md` y explica la excepción E3.
4. **(2 min) Procedimiento fallando y disparador actuando:** `\i sql/pruebas/demostracion_entrega3.sql` (secciones 1 y 2).
5. **(1 min) Transacción deshecha:** sección 3 de la demostración y, si hay tiempo, `transacciones.sql`.
6. **(2 min) Dos usuarios:** abre dos terminales con los scripts de aislamiento A y B.
7. **(1 min)** Repositorio: historial de commits de los cuatro integrantes, `.gitignore`, declaración de IA.

**Todos deben poder responder.** Reparto sugerido: uno JOIN + normalización, otro procedimientos, otro disparadores, otro transacciones + aislamiento. Cada uno debe poder explicar *cualquier* línea de su parte.

### Preguntas probables y respuesta corta

- **¿Qué diferencia hay entre `WHERE` y `ON` en un `LEFT JOIN`?** El `ON` decide con qué filas se empareja; el `WHERE` filtra el resultado ya unido y puede convertir el `LEFT` en `INNER`.
- **¿Para qué sirve `RAISE EXCEPTION` y qué le pasa a la transacción?** Detiene la ejecución con un mensaje y aborta la transacción: lo hecho hasta ahí se deshace.
- **¿Por qué `BEFORE` para rechazar y `AFTER` para la bitácora?** El `BEFORE` puede cancelar la escritura; el `AFTER` registra algo que ya ocurrió.
- **¿Por qué T5 es aplazado?** Porque valida una suma de varias filas y solo tiene sentido al final de la transacción.
- **¿Qué es un savepoint?** Un punto dentro de una transacción al que se puede volver sin deshacer lo anterior.
- **¿Qué pasa con las secuencias (IDs) al hacer `ROLLBACK`?** Los números consumidos no se devuelven: quedan huecos. Es normal.
- **¿Por qué `auditoria.fecha` es `DATE`?** Por la regla de la rúbrica de la Entrega 2 (D34). El orden lo da `id_auditoria`.
- **¿Qué se les quedó fuera?** `SERIALIZABLE` no se usa (D39); la aplicación Java no se modificó: ahora la base repite sus reglas y la protege aunque la app falle.

---

## 8. Lo que debes saber de lo que hizo la IA (declaración de uso)

La IA escribió las migraciones 018 y 019, los guiones y esta guía; **el grupo debe revisar y poder explicar cada línea**. Cómo se verificó: se reconstruyó la base desde cero con las 19 migraciones y la semilla en PostgreSQL 16; 34 comprobaciones automáticas de procedimientos y disparadores; los guiones de transacciones y de aislamiento se ejecutaron con dos sesiones reales y su salida está versionada en `documentacion/entrega3/`. Hallazgos que la verificación encontró y se corrigieron: (1) el orden de la semilla (remisiones antes de calificaciones) por el disparador T1; (2) el `FOR UPDATE` con `JOIN` que daba "no existe" falso (D36); (3) `fecha_consentimiento` no debe pisarse al elegir abogado (el consentimiento se da al remitir el caso).

Falta que **cada integrante** complete su fila en `documentacion/declaracion_uso_ia.md` y la suba en su propio commit, y que ejecute `scripts/verificar_desde_cero.ps1` en su equipo (con PostgreSQL 18 el resultado debe ser el mismo).
