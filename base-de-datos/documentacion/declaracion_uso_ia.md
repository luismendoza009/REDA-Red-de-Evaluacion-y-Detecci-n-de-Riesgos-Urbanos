# Declaración de uso de inteligencia artificial

> La política del curso exige declarar **para qué** se
> usó IA, **en qué partes** y **cómo se verificó**. Cada integrante debe poder explicar cualquier línea.

**Herramientas:** Claude (Anthropic), mediante Claude Code en VS Code y, para la Entrega 3, en una sesión de Claude con acceso a una base PostgreSQL 16 propia de pruebas, para el desarrollo técnico descrito en esta declaración. ChatGPT (OpenAI) se utilizó como apoyo conversacional individual de Carlos para revisar y actualizar la documentación de la Entrega 2, según se detalla en su fila.

## Base de Datos I

| Parte | Qué hizo la IA | Cómo se verificó |
|---|---|---|
| Migraciones 001–014 | Redactó el DDL a partir del esquema de la Entrega 1 y de las decisiones del grupo (enfoque probatorio, elección del abogado por el ciudadano, calificaciones, topes de los textos) | Se ejecutan en orden sobre una base vacía de PostgreSQL 18 (`scripts/migrar.ps1 -Recrear` y `scripts/verificar_desde_cero.ps1`). 35 pruebas negativas (`sql/pruebas/probar_restricciones.sql`) comprueban que cada restricción clave rechaza datos inválidos y que la detiene la restricción esperada |
| `scripts/migrar.ps1` | Lo escribió | Se ejecutó sobre base vacía y se volvió a ejecutar para comprobar que no reaplica migraciones |
| Generador y datos semilla | Escribió el generador en Python | 17 comprobaciones de coherencia (`sql/pruebas/verificar_semilla.sql`), todas en 0. Al agregar versiones, cálculos y tokens se comprobó con `git diff` que las filas anteriores no cambiaron |
| Guion de demostración | Escribió `sql/pruebas/demostracion_tres_casos.sql` | Ejecutado con la semilla: las consultas muestran registros y las cuatro sentencias de rechazo terminan en ERROR con el nombre de su restricción. Evidencia: `documentacion/entrega2/evidencia_tres_casos.txt` |
| Banco de consultas | Redactó las 10 consultas | Cada resultado se recalculó por otro camino SQL (`sql/consultas/verificacion_consultas.sql`). Las cifras de C02 y C07 se comprobaron a mano |
| Evidencia de índices | Diseñó el experimento y escribió el script | Los planes de ejecución reales quedaron en `evidencia_indices.txt` |
| Auditoría de normalización, correcciones, decisiones | Redactó los borradores | **Pendiente: revisión del grupo** |
| Diagrama EER | Escribió el generador y la especificación de la disposición | Revisión visual del PNG; el `.drawio` se abre en app.diagrams.net |
| **Entrega 3** — procedimientos (`018_procedimientos.sql`) | Escribió los cuatro procedimientos del negocio, con sus validaciones y mensajes | `sql/pruebas/probar_procedimientos_disparadores.sql`: 34 comprobaciones (cada rechazo exige el mensaje esperado y cada llamada correcta se comprueba en las tablas). Evidencia: `documentacion/entrega3/evidencia_procedimientos_disparadores.txt` |
| **Entrega 3** — bitácora y disparadores (`019_auditoria_y_disparadores.sql`) | Escribió la tabla `auditoria` y cinco disparadores con su justificación de momento, nivel y aplazamiento | Las mismas pruebas, más la reconstrucción desde cero (migraciones 001 a 019 + semilla) con la semilla y las 40 pruebas negativas anteriores sin cambios. El orden de la semilla se ajustó (remisiones antes de calificaciones) por el disparador T1 |
| **Entrega 3** — consultas JOIN | Escribió J1 a J5 con la pregunta del negocio y la explicación de las filas | Se ejecutaron y se contó a mano el contraste J3 (8 filas) contra J3b (7 filas). Evidencia: `evidencia_consultas_join.txt` |
| **Entrega 3** — transacciones y aislamiento | Escribió `transacciones.sql` y las sesiones A y B | Se ejecutaron con **dos sesiones reales de `psql`** a la vez (la segunda queda esperando el candado). Salidas en `evidencia_transacciones.txt` y `evidencia_aislamiento_sesion_A/B.txt`. La prueba con dos sesiones destapó un error real (`FOR UPDATE` junto con `JOIN` devolvía "el caso no existe"), corregido y registrado como D36 |
| **Entrega 3** — auditoría de normalización, decisiones D35 a D40, diccionario, guía de estudio | Actualizó la auditoría (tabla 26, E2 y E6), agregó las decisiones, regeneró el diccionario con la consulta de siempre y redactó la guía | **Pendiente: revisión del grupo.** El diccionario se regeneró desde el esquema real |

## Programación 3

| Parte | Qué hizo la IA | Cómo se verificó |
|---|---|---|
| Backend Spring Boot (capas, dominio, seguridad, API) | Escribió el código | 81 pruebas unitarias y 17 de integración contra PostgreSQL (`mvn verify -Pintegracion`). `ddl-auto=validate` comprueba que las entidades coinciden con las migraciones |
| Auditorías GRASP y SOLID | Revisó su propio código, encontró los hallazgos y aplicó las correcciones | Las pruebas pasan igual antes y después de la refactorización; el código anterior quedó en `programacion/documentacion/auditorias/antes/` |
| Interfaz web (mapa, formularios, vistas por rol) | Escribió HTML, CSS y JavaScript | Capturas automáticas con Edge en modo escritorio y celular (390 px), con sesiones de cada rol |
| Paleta de colores | Aplicó una paleta validada | Validador de contraste y daltonismo sobre el fondo oscuro |

## Errores que la verificación encontró (y se corrigieron)

- (Entrega 3) Con dos sesiones a la vez, `SELECT ... JOIN ... FOR UPDATE` en una sola sentencia devolvía 0 filas cuando la otra sesión cambiaba el estado: se separó el candado de la lectura (D36).
- (Entrega 3) El disparador de calificaciones exigía la remisión aceptada y la semilla insertaba las calificaciones antes: se invirtió el orden en el generador.
- (Entrega 3) Un primer borrador de `sp_elegir_abogado` pisaba `casos.fecha_consentimiento`, que se da al remitir el caso; se quitó.

- El cambio de estado guardaba el historial sin su reporte (`save` hacía `merge`): lo detectó la prueba de punta a punta.
- Un reporte rechazado contaba como antecedente: se vio en la prueba del flujo de la demo.
- Al subir una foto, revisar el hash antes que el permiso revelaba que la foto existía.
- Una prueba de privacidad daba falso positivo con "pavimento fracturado": se cambió a comparación exacta.

## Lo que la IA NO decidió

- El cambio de enfoque del negocio, que el ciudadano elija a su abogado, las calificaciones y que las fotos sean privadas (decisiones del grupo).
- Los supuestos marcados en los `decisiones.md`, que quedan para validar con el grupo.

## Quién revisó cada parte

Cada integrante completa **su propia fila** y la sube en **su propio commit**: así el historial muestra
que cada uno leyó y verificó lo que firma.

| Integrante | Partes que revisó y verificó | Qué corrigió o reescribió a mano | Conforme |
|---|---|---|---|
| Rafael Alfonso Rivera Restrepo | Ejecutó `scripts/verificar_desde_cero.ps1` en su equipo (PostgreSQL 18) sobre una base vacía: las 14 migraciones y la semilla corren sin errores, 35 de 35 pruebas negativas rechazadas por la restricción esperada, 17 de 17 comprobaciones de la semilla en 0 y 10 de 10 consultas verificadas. Salida en `documentacion/entrega2/evidencia_verificacion.txt` | — | Sí |
| Ivan Andrés Rodriguez Rodriguez | | | |
| Luis Eliecer Mendoza Perpiñán | Revisó el repositorio contra la rúbrica de la Entrega 2 (esquema, restricciones, datos de prueba, sustentación y repositorio) ubicando cada criterio en las migraciones, la semilla, las pruebas y `decisiones.md`. Ejecutó en su equipo (PostgreSQL 18) `scripts/verificar_desde_cero.ps1` con las migraciones 001–014: 35 de 35 pruebas negativas rechazadas por la restricción esperada, 17 de 17 comprobaciones de la semilla en 0 y 10 de 10 consultas verificadas. Ejecutó `sql/pruebas/demostracion_tres_casos.sql`: las consultas devuelven filas y las cuatro sentencias de rechazo terminan en ERROR con el nombre de su restricción. La IA lo asistió con los comandos de terminal (Git, PowerShell y `psql`): actualizar ramas, ejecutar las verificaciones y crear las ramas y Pull Requests. **Entrega 3 (10-12-2026, su equipo, PostgreSQL 18, base aparte `reda_verificacion`):** ejecutó `scripts/verificar_desde_cero.ps1` con las migraciones 001–019 y la semilla: 40 pruebas negativas rechazadas por la restricción esperada, 19 de 19 comprobaciones de la semilla en 0, 10 de 10 consultas verificadas, `probar_procedimientos_disparadores.sql` hasta "TODAS LAS PRUEBAS DE LA ENTREGA 3 PASARON" (el guion cuenta 33 líneas OK; la 34.ª, la del disparador aplazado, sale como NOTICE), 6 de 6 consultas JOIN sin error y `transacciones.sql` con el resultado esperado (quedan T-A y la parte 1 de T-C; T-B no deja nada). Ejecutó `mvn verify -Pintegracion` contra esa base con los disparadores nuevos: 89 pruebas unitarias y 19 de integración sin fallas, sin cambiar la aplicación Java. Ejecutó las sesiones A y B de aislamiento como dos `psql` simultáneos (los ENTER se enviaron con un script auxiliar, no a mano): con A sin confirmar, `pg_stat_activity` mostró a B esperando un candado (`Lock / transactionid`); al confirmar A, B recibió "El caso 4 ya no está disponible"; en READ COMMITTED A leyó 11 y luego 12 reportes de la zona 1, en REPEATABLE READ 12 y 12. La IA (Claude Code) ejecutó estos comandos en su equipo y le mostró las salidas | Con la IA corrigió `scripts/verificar_desde_cero.ps1`: en Windows PowerShell 5.1 se cortaba en el primer NOTICE de `psql` (sección 5) aunque las pruebas pasaban | Sí |
| Carlos Eduardo Camelo Montaño | Revisó la documentación de la Entrega 2 con apoyo de ChatGPT; contrastó las cifras y rutas del generador con las evidencias versionadas; actualizó el generador para reflejar 14 migraciones, 35 pruebas negativas, 17 comprobaciones de semilla y 10 consultas verificadas; regeneró el Word y exportó el PDF desde Codespaces | Supervisó los ajustes documentales y ejecutó el generador y la exportación desde Codespaces | Pendiente de revisión visual final del Word y el PDF |
