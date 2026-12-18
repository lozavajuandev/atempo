# Atempo — plan de mejoras

Fecha: **2026-10-09**. Estado: **propuesta documentada, pendiente de implementación**.

La [investigación](RESEARCH.md) contiene la comparación de 11 productos y las fuentes. Este documento define qué construir, en qué orden y cómo comprobar el comportamiento. [BACKLOG.md](BACKLOG.md) es la lista operativa; [PRODUCT.md](PRODUCT.md) describe el producto actualmente acordado e implementado.

## 1. Dirección del producto

**Organizar mi jornada, iniciar una sesión con intención y entender mi tiempo activo sin sacar mis datos del Mac.**

Se conserva Atempo, macOS 14+, SwiftUI/AppKit/SwiftData, GPL-3.0, el monograma y la identidad brutalista negra con azul neón. Sin cuenta ni servicios remotos. Los iconos de otras aplicaciones conservan su aspecto original.

Perfiles de uso asumidos para esta propuesta:

- Persona con horario fijo que quiere separar trabajo y tiempo personal.
- Persona con jornada flexible o turnos que quiere controlar cuándo se mide.
- Estudiante o creador que utiliza el temporizador sin registrar actividad.

Estas son hipótesis de diseño, no segmentos validados con entrevistas. Se mantienen alternativas explícitas para no obligar a todos a la misma rutina.

## 2. Entregas y prioridad

La versión actual es 0.1.0. Se proponen 0.2, 0.3 y 0.4 como incrementos de desarrollo; sus nombres no implican fechas ni publicación aprobada.

| Entrega | Resultado para el usuario | Tickets | Condición de salida |
| --- | --- | --- | --- |
| **Base** | Conservar preferencias y controlar la captura con una política coherente | AT-001, AT-002, AT-004 | Migración compatible y verificación de límites de medición |
| **0.2 — Mi jornada** | Reconocer apps, configurar horarios y empezar con preferencias | AT-101 a AT-106 | Iconos, horario, onboarding, reglas y estados funcionan conjuntamente |
| **Base para ampliar datos** | Evolucionar sesiones y consultar historial sin cargarlo entero | AT-003 | Esquema/payload compatibles y consultas por rangos |
| **0.3 — Sesiones con intención** | Preparar foco, cambiar de perfil y operar desde el sistema | AT-201 a AT-205 | Intención/perfil recuperables; accesos rápidos y pausas consistentes |
| **0.4 — Comprender y conservar** | Comparar periodos, fijar metas y controlar datos | AT-301 a AT-307 | Métricas explicables y backup/importación sin duplicación |
| **Descubrimiento** | Evaluar bloqueo, calendario y otras expansiones | AT-401 a AT-405 | Prototipo y decisión de producto, antes de comprometer implementación |

Prioridades: **P0** protege datos o precisión; **P1** resuelve el flujo principal; **P2** amplía comodidad o análisis. Esfuerzo: pequeño, medio, grande, o por investigar. No se asignan horas sin descomponer y observar el trabajo real.

Orden recomendado dentro de 0.2: **AT-001 → AT-101 → AT-002/102 → AT-104/106 → AT-103/105 → AT-004**. Las barras indican trabajo relacionado, no delegación obligatoria. AT-004 se prepara al inicio y cierra la entrega. No hace falta esperar a informes avanzados para entregar los iconos.

## 3. Cómo se verá el flujo principal

### Primer uso

1. **Elige cómo usar Atempo:** solo temporizador, aplicaciones o aplicaciones + sitios web.
2. **Define tu jornada:** horario fijo, flexible o por turnos. Este paso se omite en modo temporizador.
3. **Elige tu ritmo:** preset o duración personalizada.
4. **Elige apps y privacidad:** categorías, exclusiones y navegadores opcionales. Se puede hacer después.
5. **Revisa y comienza:** qué se mide, cuándo, dónde se guarda y primer inicio de sesión.

Habrá Atrás y “Configurar después”; cada pantalla hace una sola tarea. “Configurar después” en una instalación nueva usa solo temporizador y no concede captura. En una instalación existente conserva su configuración. No se solicitan notificaciones, Automation o inicio al iniciar sesión en una cadena obligatoria de diálogos.

### Uso diario

Hoy muestra temporizador, estado de captura, horario/fin de jornada y actividad reciente. Una fila identifica la aplicación por icono y nombre. Su menú permite categorizar o excluir. El menú de macOS permite iniciar/pausar sesión, pausar captura y activar una excepción de horario con duración visible.

### Revisión

Informes presenta tiempo activo, foco activo y Pomodoros completos con definiciones accesibles. Apps y sitios están separados. Los filtros y periodos no cambian las reglas de medición. Más adelante, una revisión semanal ofrece observaciones locales verificables y enlaces al detalle.

### Organización de Ajustes

**Foco · Jornada · Aplicaciones y sitios · Privacidad y datos · General**. Las preferencias avanzadas quedan aquí, no en el camino de iniciar un Pomodoro. Mantener la navegación nativa, controles de teclado y el contraste definido en [DESIGN.md](DESIGN.md).

## 4. Bases técnicas

<a id="at-001"></a>
### AT-001 — Migración compatible de preferencias

**P0 · Medio · Antes de añadir campos.**

Añadir versión de formato, decodificación explícita con valores de respaldo y migrador desde `Atempo.preferences.v1` y la configuración anterior de FocusApp. No basta con poner un valor inicial a una propiedad nueva en un `Codable` con decodificación sintetizada.

Criterios de aceptación:

- Conservar timer, idle, sonido, captura, navegadores, reglas y finalización del onboarding.
- Una instalación existente queda sin restricción horaria nueva hasta que el usuario configure una; nunca se activa captura que estuviera apagada.
- Separar consentimiento de captura, pausa manual y límite horario. La pausa manual sobrevive a reinicios hasta reanudarla.
- Preferencias corruptas o de versión futura incompatible muestran recuperación explícita; no se sobrescriben automáticamente con valores vacíos. La migración es idempotente.

<a id="at-002"></a>
### AT-002 — Política única de captura y motor de jornada

**P0 · Grande · Depende de AT-001.**

Crear `WorkSchedule`/`ScheduleRevision` y una `TrackingPolicy` determinista en AtempoCore. La política recibe reloj/calendario/zona y devuelve permiso de medir, motivo y próxima frontera. AppKit aporta sueño/sesión/foreground; no decide el horario por su cuenta.

Precedencia:

1. Fallo de almacenamiento, captura desactivada o pausa manual: no medir.
2. Mac dormido, sesión inactiva o inactividad detectada: no medir.
3. Fuera de horario con restricción activa: no medir, salvo excepción temporal explícita.
4. Aplicación/dominio excluido: no medir esa actividad.
5. Resto: medir; falta de permiso web reduce detalle, no elimina tiempo de la app.

La excepción solo evita el límite horario. No evita exclusiones, pausas, consentimiento, inactividad ni fallos. El temporizador funciona por separado y no activa captura al iniciarse.

Criterios de aceptación:

- Cortar intervalos exactamente en las fronteras calculadas y volver a evaluar al despertar, cambiar zona o editar jornada. No prolongar el último intervalo durante huecos.
- Aplicar la misma política al sondeo web y a su callback. Invalidar respuestas pendientes si cambia la captura; una respuesta tardía no reintroduce un hostname.
- No programar consultas al navegador fuera de la captura permitida. El estado identifica la próxima apertura/fin del horario cuando corresponde.
- Mantener la corrección retroactiva de idle y los checkpoints sin duplicar ni sumar sitios dos veces.

<a id="at-003"></a>
### AT-003 — Evolución de datos y consultas acotadas

**P0 · Grande · Antes de AT-201 y AT-301/304/305/307.**

Versionar esquema SwiftData y envelopes JSON de sesiones/checkpoints. Aceptar el JSON actual como formato legado. Separar repositorio de historia y cálculo de informes de la coordinación de `AppModel`; mantener los algoritmos en AtempoCore.

Criterios de aceptación:

- Migrar una copia de fixture de la base actual conservando intervalos, UUID, sesiones, pausas y checkpoint. Un error no crea una base alternativa vacía.
- Consultar sesiones que intersectan el rango, incluidas las que comenzaron antes; introducir campos indexables/versionados si el payload actual no permite esa consulta.
- Consultar Hoy y el periodo solicitado como rangos necesarios, sin cargar los meses entre ambos. Invalidar agregados al guardar, cambiar reglas o borrar datos.
- Preparar fixtures sintéticos de historial extenso y medir tiempo/memoria antes de fijar un objetivo de rendimiento. El contador por segundo no debe recalcular todo el historial ni resolver iconos de nuevo.
- Perfilar CPU, energía y despertares con timer activo/inactivo y detalle web encendido/apagado. Reducir trabajo y consultas innecesarias sin degradar fronteras de tiempo o corrección de idle; no declarar mejoras de batería sin mediciones comparables.

<a id="at-004"></a>
### AT-004 — Precisión y cierre de entrega

**P0 · Medio · Transversal; cierra cada incremento.**

Mantener las verificaciones manuales pendientes en el backlog. Para implementación, cubrir relojes inyectados, horario nocturno/DST, idle en frontera, pausa/reinicio, sueño/retorno, permiso web denegado/revocado, fallo de almacenamiento y callbacks tardíos. Reconciliar total de pantalla, desglose por apps y CSV con un recorrido controlado.

Validar teclado, VoiceOver y contraste sin depender únicamente del color. Normalizar o rechazar intervalos superpuestos en futuras importaciones. Los sitios son subconjunto de apps; los eventos manuales no son pantalla. Ejecutar el flujo de pruebas/build del repositorio al implementar; no confundir build universal con prueba de ejecución en Intel ni con notarización.

## 5. Entrega 0.2 — Mi jornada

<a id="at-101"></a>
### AT-101 — Iconos reales de aplicaciones

**P1 · Pequeño · Puede entregarse primero.**

Crear `AppIconProvider` y `AppIdentityView`. Resolver bundle ID → aplicación local → `NSWorkspace.icon(forFile:)`. Reutilizar en Hoy, timeline, rankings, selector y reglas.

Criterios de aceptación:

- Iconos a tamaño coherente (propuesta 20–24 pt), nombre accesible y alineación estable. El icono decorativo no duplica la lectura de VoiceOver.
- Caché de memoria; actualización al cambiar/reinstalar una app, con trabajo de resolución fuera de la ruta de renderizado. Respetar las reglas de concurrencia de AppKit.
- Apps ausentes, varias instalaciones o iconos ilegibles usan resolución determinista/reserva, sin crash ni filas vacías. La identidad histórica sigue siendo bundle ID + nombre registrado.
- No guardar imágenes en cada intervalo ni descargar favicons. No recolorear logos de terceros de azul.

<a id="at-102"></a>
### AT-102 — Editor de jornada y excepciones

**P1 · Grande · Depende de AT-001/002.**

Modelo: días semanales y uno o varios intervalos por día; minutos locales, cruce de medianoche explícito, zona del sistema y revisiones con `effectiveFrom`. Las revisiones iniciales pueden guardarse junto con las preferencias versionadas; mantenerlas al exportar/restaurar y no sobrescribir el horario anterior.

Opciones de captura: **solo durante mi jornada** o **siempre que esté activada**. “Flexible” no restringe horas; conserva pausa manual. El usuario nuevo confirma su elección; una actualización preserva captura sin horario hasta configurar la nueva preferencia.

Ejemplos: lunes–viernes 09:00–18:00; 09:00–13:00 y 14:00–18:00; viernes 22:00–sábado 06:00. Un rango con igual inicio/fin es inválido; no significa 24 horas. Rechazar solapamientos incluyendo el día siguiente de un turno nocturno.

Decisión inicial sobre zona/DST: seguir la zona del Mac. Hora inexistente se mueve al siguiente instante local válido; en hora repetida, usar primera ocurrencia para inicio y última para fin, y unir intervalos para contar cada instante una sola vez. Mostrar una explicación breve y validar estos casos con Calendar. No añadir una segunda modalidad de zona fija en esta entrega.

Criterios de aceptación:

- Selector por día, copiar a otros días, varios tramos y resumen semanal comprensible; formatos horarios según locale.
- “Medir durante 30 minutos / 1 hora / hasta el próximo límite” crea excepción con caducidad visible. No se reanuda una pausa manual; hace falta reanudar explícitamente.
- Al reiniciar o despertar, resolver la vigencia de excepciones y horario desde fechas persistidas. El final de jornada no termina por fuerza un Pomodoro.
- Cambios aplican desde ahora. La clasificación futura por jornada usa la revisión vigente en cada fecha, no el horario más reciente para toda la historia. No reconstruir tiempo no capturado.

<a id="at-103"></a>
### AT-103 — Onboarding con preferencias y primer valor

**P1 · Medio · Depende de AT-001/102/104/106.**

Flujo de cinco pasos descrito arriba, ramificado por modo. Presets propuestos: 25/5/15, 50/10/20 y personalizado, con pausa larga cada cuatro focos completos inicialmente. Son opciones de ritmo, no recomendaciones científicas de rendimiento.

Criterios de aceptación:

- Editar un borrador local; Atrás conserva elecciones. Guardar la configuración final de manera coherente, con estado de onboarding versionado. No capturar antes de “Comenzar”.
- Mostrar solo navegadores instalados compatibles, con selección voluntaria; los demás se configuran después. Explicar y pedir Automation solo al activar/probar un navegador elegido mediante acción explícita. Un permiso denegado no impide continuar con seguimiento de apps.
- Notificaciones e inicio al iniciar sesión son opcionales. No pedir Accesibilidad ni grabación de pantalla para las funciones actuales. La verificación de permisos no persiste navegación de prueba.
- Resumen: modo, jornada, preset, exclusiones y almacenamiento local. Acción final lleva a Hoy y permite iniciar el primer foco.
- Usuarios existentes no repiten el flujo obligatoriamente. “Reconfigurar” desde Ajustes trabaja en borrador y permite cancelar sin alterar preferencias activas. Los estados vacíos distinguen timer-only, captura apagada, falta de permiso y falta de datos.

<a id="at-104"></a>
### AT-104 — Categorías y exclusiones reconocibles

**P1 · Medio · Depende de AT-101.**

Selector buscable de aplicaciones registradas e instaladas en ubicaciones de apps conocidas, sin explorar documentos del usuario. Mostrar nombre/icono; mantener el bundle ID como detalle avanzado. Menú contextual en filas: cambiar categoría, excluir, ver regla.

Criterios de aceptación:

- Crear/editar regla sin escribir un identificador técnico. Elegir dominios desde los ya registrados y admitir entrada manual validada.
- Explicar que cambiar categorías/exclusiones afecta informes históricos según las reglas actuales, mientras no borra el dato subyacente ya guardado. Ofrecer eliminación de datos como acción separada.
- Mantener precedencia actual: exclusión de app domina dominio; categoría de dominio domina categoría del navegador. Evitar reglas duplicadas/conflictivas silenciosas.
- Conservar seis categorías actuales en 0.2. Subdominios y categorías propias quedan en AT-307; no añadir heurísticas que clasifiquen una app como distracción sin elección del usuario.

<a id="at-105"></a>
### AT-105 — Ajustes, idioma y accesibilidad

**P1 · Medio · Después de estabilizar los flujos 0.2.**

Organizar Ajustes por las cinco áreas propuestas. Localizar español/inglés con idioma del sistema y preferencia opcional; separar claves internas de etiquetas traducidas. No cambiar las identidades de categorías ni romper reglas guardadas al traducir.

Criterios de aceptación:

- Fechas, plurales y 12/24 horas coherentes; etiquetas no truncadas en el tamaño mínimo de ventana.
- Todo el onboarding y editor de jornada se puede completar con teclado; campos, errores y estados tienen nombres de VoiceOver.
- Estado y selección se comunican con texto/forma además de azul. Respetar Reduce Motion y controles nativos.
- Cambios de configuración avanzada permanecen en Ajustes; iniciar/pausar foco sigue siendo una acción directa.

<a id="at-106"></a>
### AT-106 — Estado de medición que explica lo que ocurre

**P1 · Medio · Depende de AT-002.**

Usar un estado tipado compartido por menú, Hoy y Ajustes: midiendo, captura apagada, pausa manual, fuera de jornada, inactivo, excluido y error de almacenamiento. El permiso/detalle del navegador es un estado adicional, no un fallo global.

Criterios de aceptación:

- No decir “midiendo” solo porque un toggle esté habilitado. Mostrar “Fuera de jornada · próxima apertura …” o “Safari: solo tiempo de aplicación”, según corresponda.
- Acción apropiada: reanudar, editar jornada, medir temporalmente o reintentar permiso/almacenamiento. No reintentar permisos en un bucle automático.
- Definición visible de foco activo: tiempo medido que coincide con un temporizador de foco en marcha. Temporizador fuera de captura muestra “actividad no medida”.
- No presentar ausencia de detalle web como cero uso web. Un porcentaje de cobertura histórica necesitará intervalos de disponibilidad reales; no se calcula con uptime supuesto en esta entrega.

## 6. Entrega 0.3 — Sesiones con intención

<a id="at-201"></a>
### AT-201 — Intención y cierre de sesión opcionales

**P1 · Medio · Depende de AT-003.**

Campo opcional antes de iniciar: “¿Qué quieres avanzar?”. Etiqueta ligera y nota/reflexión voluntaria al terminar, sin interrumpir el inicio de la pausa.

Criterios: texto escrito por el usuario, local y editable; límites razonables de longitud; sesiones antiguas sin metadatos siguen válidas; intención conservada al pausar/reiniciar y visible en historial/exportación compatible. No capturar títulos de ventana para rellenarla. Finalizar antes de tiempo sigue sin contar como Pomodoro completo.

<a id="at-202"></a>
### AT-202 — Perfiles de foco

**P1 · Medio · Depende de AT-001/201.**

Perfiles locales como Escritura, Código, Estudio o Personalizado: preset de duración, apps/sitios elegidos como alineados y preferencias de pausas. Elegir perfil no aplica bloqueo.

Criterios: crear/duplicar/editar/eliminar; guardar snapshot del perfil al comenzar una sesión para que sus métricas no cambien al editarlo después; sesión en curso conserva sus tiempos; siguiente foco comienza manualmente por defecto. Inicio automático de descansos, si se ofrece, es opt-in y nunca inicia un nuevo foco sin acción del usuario.

<a id="at-203"></a>
### AT-203 — Shortcuts y acciones rápidas

**P1 · Medio · Depende de AT-201/202.**

Exponer App Intents para iniciar con perfil, pausar/reanudar/finalizar foco y pausar/reanudar captura. Verificar disponibilidad real en macOS 14 antes de usar APIs recientes. [App Shortcuts de Apple](https://developer.apple.com/documentation/appintents/app-shortcuts).

Criterios: acciones idempotentes/contextuales (iniciar no reemplaza una sesión activa sin tratar el conflicto); controles disponibles desde Shortcuts; atajo global puede asignarse allí sin añadir observación del teclado; no publicar hostnames/historial en Spotlight ni exigir permiso de Accesibilidad. Las acciones de captura respetan horario y consentimiento.

<a id="at-204"></a>
### AT-204 — Temporizador flotante y modo de menú

**P2 · Medio.**

Panel pequeño opcional con tiempo, intención abreviada y pausa. Preferencia para trabajar principalmente desde la barra de menú y abrir el dashboard cuando se necesita.

Criterios: NSPanel no roba foco; control de visibilidad y teclado; posición restaurada dentro de pantallas existentes; no mostrar intención en presentaciones si el usuario elige ocultarla; menú sigue operativo al cerrar panel/ventana. Cambio de modo Dock/menú no pierde sesión ni historial y conserva icono Atempo.

<a id="at-205"></a>
### AT-205 — Pausas y cierre de jornada sin ruido

**P2 · Medio · Depende de AT-102/106.**

Recordatorios locales configurables, aplazar/omitir, sonidos opt-in y resumen opcional al cerrar la jornada. Una pantalla de pausa puede sugerir apartarse de la pantalla sin pedir que se complete una tarea.

Criterios: no duplicar aviso del Pomodoro; no acumular notificaciones dormidas para dispararlas al despertar; ventanas silenciosas/jornada respetadas; permiso denegado mantiene señales dentro de la app; resumen basado en datos reales del día y con acceso al informe. No bloquear pantalla ni reiniciar foco automáticamente. No prometer detección universal de reuniones o modo No molestar sin comprobar APIs disponibles.

## 7. Entrega 0.4 — Comprender y conservar

<a id="at-301"></a>
### AT-301 — Informes mensuales, personalizados y comparables

**P1 · Grande · Depende de AT-003/106.**

Mes y rango personalizado, distribución por hora/día, filtros por app/sitio/categoría y comparación con periodo anterior. Ofrecer tabla/texto accesible junto al gráfico.

Criterios: comparaciones entre periodos completos o igual parte transcurrida, claramente rotuladas; zonas/medianoche/DST tratados con Calendar; sitios no se añaden al total; explicar días sin captura y cambios de categorías; no cargar historial ajeno al rango; seleccionar barra/fila lleva al detalle.

<a id="at-302"></a>
### AT-302 — Metas personales y días de descanso

**P1 · Medio · Depende de AT-102/301.**

Objetivo diario/semanal voluntario de Pomodoros o foco activo. Mostrar por separado duración planificada y minutos activos medidos. Vacaciones/días libres pueden excluirse del calendario de metas sin borrar actividad.

Criterios: elegir unidad y valor, cambiar/desactivar, guardar revisiones prospectivas y definir días aplicables; no repartir objetivos sobre días libres; en timer-only ofrecer Pomodoros, no un objetivo de foco activo imposible de medir. Evitar presión por rachas perdidas o presentar la meta como medida de calidad del trabajo.

<a id="at-303"></a>
### AT-303 — Insights locales y métricas explicables

**P2 · Grande · Depende de AT-202/301/302.**

Reglas deterministas para observaciones semanales: franjas con más foco medido, distribución de categorías y cumplimiento de la meta elegida. Cada observación enlaza su periodo y datos; no requiere IA ni backend.

Criterios: umbral mínimo de datos configurable/explicado, sin conclusiones cuando falta evidencia; separar actividad alineada con perfil, otras categorías y desconocida. Para sesiones de perfil: proporción alineada = segundos medidos en apps/sitios elegidos / segundos activos medidos durante foco, junto con minutos no medidos y sin clasificar. No presentarla como atención mental.

Cambios de aplicación, si se incluyen, se llaman cambios de contexto, no distracciones: definir previamente filtro de transiciones breves y tratamiento de exclusiones. No lanzar un score global de productividad sin una definición auditable y una razón de uso validada.

<a id="at-304"></a>
### AT-304 — Tiempo manual y correcciones

**P2 · Grande · Depende de AT-003/301.**

Registrar reunión, lectura u otro trabajo fuera del ordenador con origen manual; editar/borrar entradas propias. Ofrecer corrección de categorías sin alterar duración medida.

Criterios: mostrar origen medido/manual; tiempo manual no suma a pantalla activa ni a foco activo de Pomodoro; resumen de trabajo combinado usa unión y explica solapamientos; advertir conflictos antes de guardar; historial original y corrección tienen semántica definida, reversible. No fingir que un timer ejecutado durante una reunión demuestra uso activo.

<a id="at-305"></a>
### AT-305 — Backup portable e importación

**P1 · Grande · Depende de AT-003.**

Formato JSON versionado con intervalos, sesiones, reglas, preferencias/revisiones y futuros eventos manuales; rangos de exportación claros. Captura activada, permisos, login item y acciones OS no se reactivan por importar otro Mac. Los iconos se vuelven a resolver localmente.

Criterios: previsualización con cantidades, rango y conflictos; UUID idénticos se omiten, conflictos se reportan y no sobrescriben por defecto; validar rangos/solapamientos antes de mutar; importación atómica con rollback; round-trip conserva métricas; separar “combinar historial” de “restaurar configuración”, manteniendo el consentimiento del dispositivo actual. Un CSV analítico no se presenta como backup completo.

<a id="at-306"></a>
### AT-306 — Retención y gestión de privacidad

**P2 · Medio · Después de AT-305.**

Opciones de 30/90/365 días o conservar hasta borrar, con valor actual preservado por defecto. Vista de ubicación de datos, exportar, borrar rango y estado de limpieza.

Criterios: mostrar qué se eliminará antes de activar una política; ofrecer exportación; ejecutar limpieza transaccional y no tocar sesiones/checkpoint activos; definir recorte de intervalos y sesiones que cruzan el límite; no pedir backup otra vez para cada ejecución de una política ya elegida. Excluir una app no borra registros históricos: ofrecer borrado explícito por identidad si se incorpora ese filtro.

<a id="at-307"></a>
### AT-307 — Categorías propias y reglas de subdominios

**P2 · Grande · Depende de AT-003/104/301.**

Categorías con ID estable, nombre editable y símbolo; preservar las categorías iniciales al migrar. Reglas de dominio exacto o “incluye subdominios”, elegidas explícitamente.

Criterios: renombrar no rompe referencias, eliminar requiere reasignación; resolver regla más específica de manera determinista; `example.com` no coincide con `notexample.com`; mantener exclusión de app dominante; edición informa del efecto histórico de categorías. Los colores/símbolos no convierten categorías en un ranking moral.

## 8. Descubrimiento posterior

Estos tickets son estudios/prototipos. Ninguno compromete una nueva dependencia, permiso o servicio.

<a id="at-401"></a>
### AT-401 — Viabilidad de bloqueo de distracciones

Evaluar por separado Safari, Chrome y Dia: extensión, comunicación nativa, permisos, instalación/distribución y límites. Probar perfil voluntario, salida clara y sincronización con sesión/horario. AppleScript de sondeo no demuestra bloqueo fiable. No adoptar cierre forzado de apps, modificación de hosts o enforcement prometido sin una arquitectura comprobada. Salida: matriz de soporte, prototipo local y decisión de alcance.

**Estado, 2026-12-18:** el bloqueo de apps completas ya existe en Mac. Atempo oculta la app durante la sesión, sin cerrarla ni pedir permisos. Quedan por evaluar los sitios web en Safari, Chrome y Dia.

<a id="at-402"></a>
### AT-402 — Calendario opcional

Prototipo EventKit limitado a calendarios elegidos, con actividad de lectura y confirmación antes de convertir un evento en tiempo manual. Explicar que el permiso completo del sistema permite lectura/escritura aunque Atempo no escriba. No persistir títulos/participantes automáticamente. Verificar revocación, recurrencias, eventos de día completo, zona y solapamientos. [Permisos de Apple](https://developer.apple.com/documentation/eventkit/accessing-the-event-store).

<a id="at-403"></a>
### AT-403 — Más navegadores y privacidad por navegador

Inventario de APIs/adaptadores y pruebas para navegadores adicionales, con decisión de soporte por versión. Investigar modo privado por navegador sin prometer detección universal; denegación debe mantener app-only. Explorar extensiones solo si aportan precisión o privacidad suficientes para justificar instalación y permisos.

<a id="at-404"></a>
### AT-404 — Timer flexible y ambiente local

Validar si hace falta contador ascendente o extensión deliberada de una sesión, sin alterar qué cuenta como Pomodoro completo. Prototipar sonidos ambientales locales únicamente con licencias compatibles; controles de volumen/silencio y sin streaming. Son mejoras opcionales después de comprobar el flujo principal.

<a id="at-405"></a>
### AT-405 — Proyectos ligeros e integraciones

Validar con usuarios si intención/etiqueta es suficiente o si necesitan proyecto estable. Antes de añadir proyectos, definir relación con sesiones, actividad automática y exportación. Teams, facturación, sincronización móvil/nube, IA y actualizaciones automáticas requieren decisiones independientes: no forman parte de las entregas comprometidas de esta propuesta.

## 9. Dependencias y orden de ejecución

```mermaid
flowchart TD
    A[AT-001 Preferencias compatibles] --> B[AT-002 Política de captura]
    B --> C[AT-102 Jornada]
    B --> D[AT-106 Estados]
    E[AT-101 Iconos] --> F[AT-104 Reglas]
    C --> G[AT-103 Onboarding]
    D --> G
    F --> G
    G --> H[AT-105 Ajustes e idioma]
    H --> Q[AT-004 Cierre 0.2]
    I[AT-003 Persistencia y consultas] --> J[AT-201 Intención]
    J --> K[AT-202 Perfiles]
    K --> L[AT-203 Acciones]
    I --> M[AT-301 Informes]
    C --> N[AT-302 Metas]
    M --> N
    N --> O[AT-303 Insights]
    K --> O
    I --> P[AT-305 Backup]
    P --> R[AT-306 Retención]
```

AT-204/205 se integran después de los estados/horarios; AT-304/307 después de persistencia e informes. Los tickets de descubrimiento no bloquean las tres entregas.

## 10. Validación y seguimiento sin telemetría

### Escenarios de aceptación de 0.2

1. **Solo timer:** completar onboarding sin permisos ni captura; iniciar, pausar y recuperar sesión.
2. **Jornada fija:** medir 08:59→09:01 y 17:59→18:01; persistir solo la parte permitida de 09:00–18:00.
3. **Turno partido/nocturno:** nada durante almuerzo; un turno iniciado viernes termina sábado correctamente.
4. **Pausa manual:** pausar viernes, reiniciar lunes; seguir pausado aunque abra el horario.
5. **Web parcial:** denegar Automation y mantener tiempo de app con estado claro; respuesta tardía tras pausa no guarda dominio.
6. **Idle/sueño/DST:** no sumar huecos, duplicar horas repetidas ni emitir avisos atrasados. Comprobar el límite de jornada durante la ventana provisional de idle.
7. **Actualización:** importar preferencias/fixture legado sin cambiar opciones ni forzar onboarding.
8. **Reconocimiento:** iconos correctos/fallback y categorías editables con teclado/VoiceOver; sin conexiones de red.

### Evaluación de utilidad

Cuando se valide con personas, observar si pueden configurar una jornada, identificar una app, cambiar su categoría, iniciar foco y explicar qué significa cada total sin ayuda. Medir tiempo hasta primer inicio y errores en una sesión consentida de prueba; no añadir analítica de producción. Esos resultados servirán para fijar metas concretas, todavía no medidas.

Una revisión de una semana debería responder: ¿los horarios evitaron captura personal?, ¿el onboarding necesitó demasiados pasos?, ¿las categorías ayudaron a interpretar el día?, ¿las metas motivaron o estorbaron? Si intención/etiquetas ya resuelven el contexto, proyectos e integraciones pueden seguir fuera.

### Política de entrega

Un ticket se marca hecho solo con implementación y evidencia. Registrar migraciones y cambios de métricas en CHANGELOG/PRIVACY según corresponda, actualizar backlog y revisar diff. Usar fixtures sintéticos o copias consentidas; nunca versionar actividad privada. Los gates de permisos, accesibilidad, sueño, Intel y firma/notarización siguen siendo explícitos en [BACKLOG.md](BACKLOG.md). Este trabajo de investigación no ha ejecutado pruebas ni modificado la aplicación.

**Primer trabajo recomendado:** AT-001, seguido de AT-101 y AT-002/102. Así la próxima entrega aporta valor visible y conserva la configuración e historia actuales.
