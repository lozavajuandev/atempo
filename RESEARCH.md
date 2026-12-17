# Atempo — investigación de producto

Fecha de consulta: **2026-10-09**. Base revisada: Atempo 0.1.0, commit `fee3005`.

## 1. Qué se investigó y cómo leer los resultados

La pregunta es qué necesita Atempo para convertirse en una herramienta cotidiana de foco y comprensión del tiempo: reconocer aplicaciones, respetar la jornada, configurar preferencias sin fricción y ofrecer informes que ayuden a tomar decisiones.

Se compararon **11 productos**, sus páginas y documentación oficiales, documentación de Apple y una revisión científica sobre pausas. También se revisó el código del repositorio. Es una investigación documental y una revisión estática: no se instalaron los competidores ni se midieron su precisión, consumo de batería o eficacia. Las funciones publicadas por un fabricante son evidencia de su oferta; sus promesas de productividad no son evidencia independiente de resultados.

Las recomendaciones y prioridades son nuestro análisis. No se inventan cifras de adopción, conversiones ni estimaciones de mercado. Los precios y paquetes comerciales se omiten porque no determinan este roadmap y cambian con frecuencia. Las funciones pueden variar por plataforma y edición; una página general no demuestra paridad entre Mac, móvil y Windows.

El [roadmap](ROADMAP.md) transforma esta investigación en tickets, dependencias y criterios de aceptación. Las propuestas aún no son funciones implementadas.

## 2. Comparativa de productos

| Producto | Funciones documentadas relevantes | Qué aprender para Atempo |
| --- | --- | --- |
| **Rize** | Captura automática de la ventana activa, reglas, exclusiones, horario de captura y sesiones de foco. Su configuración inicial incluye jornada, permisos y revisión de categorías. [Captura](https://docs.rize.io/automatic-tracking/tracking-overview), [primeros pasos](https://www.rize.io/guides/getting-started). | Conectar configuración, captura y revisión del día. Hacer explícito cuándo se mide. Atempo mantendrá su captura de hostnames y no necesita los títulos o URLs completos descritos por Rize. |
| **RescueTime** | Perfil de trabajo, jornada, objetivo de foco configurable, filtros de informes, pausas y preferencias de notificaciones. El horario influye en informes y objetivos; las opciones de monitorización se configuran aparte. [Configuración](https://help.rescuetime.com/article/454-configuring-your-work-settings). | Separar jornada prevista, consentimiento de captura y objetivo personal. Una persona con horario flexible no debería tener que fingir una jornada de oficina. |
| **Timing** | Aplicación nativa para Mac, timeline, reglas de asignación, entradas manuales, proyectos, calendario y exportaciones. Ofrece sincronización opcional. [Producto](https://timingapp.com/?lang=en). | Un timeline corregible y legible aporta más confianza que un gráfico aislado. Atempo puede aprender esa presentación sin recopilar rutas de archivos o detalles de ventanas. |
| **Timemator** | Historial automático y temporizadores de tareas activados por reglas de aplicaciones, archivos o ventanas; asignación manual del tiempo. Su auto-tracking utiliza permisos de Accesibilidad. [Producto](https://timemator.com/), [auto-tracking](https://timemator.com/support/auto-tracking/). | Facilitar reglas por aplicación reconocible. Para Atempo bastan inicialmente aplicación y hostname, sin ampliar los permisos para inferir documentos o proyectos. |
| **Session** | Declarar una intención, trabajar en sesiones, bloquear aplicaciones/webs, reflexionar y revisar el día. Integra dispositivos Apple y servicios como Slack. [Producto](https://www.stayinsession.com/). | Una intención opcional da sentido al Pomodoro. La reflexión debe poder omitirse; el usuario no necesita completar un formulario después de cada pausa. |
| **Focus** | Bloqueo de aplicaciones/webs con múltiples horarios semanales, Pomodoro, pausas y modos de cumplimiento estricto. [Horarios](https://heyfocus.com/docs/v1/features/schedule/). | Diseñar por separado horario laboral, sesiones y bloqueo. Un calendario de captura no debe activar automáticamente restricciones de uso. |
| **Freedom** | Listas de bloqueo, sesiones recurrentes/programadas, modo bloqueado, listas de sitios permitidos y sonidos ambientales. [Funciones](https://freedom.to/features). | Los perfiles reutilizables reducen preparación. El bloqueo estricto es otra capacidad de producto y merece un estudio técnico propio antes de prometerlo. |
| **Opal** | Temporizador, reglas de foco, métricas y recompensas; oferta para teléfono y escritorio. [Producto](https://opalapp.com/). | Dar visibilidad al progreso. Sus cifras promocionales no justifican introducir un score opaco ni prometer horas ahorradas en Atempo; tampoco se asume paridad entre plataformas. |
| **ActivityWatch** | Seguimiento automático, categorías, captura ampliable y datos locales. Su arquitectura separa recolectores, almacenamiento y visualización. [Producto](https://activitywatch.net/), [arquitectura](https://docs.activitywatch.net/en/latest/architecture.html). | La confianza local y una separación clara de responsabilidades son ventajas relevantes. Atempo puede conservar una interfaz nativa y un único flujo de actividad sin adoptar un servidor local. |
| **Super Productivity** | Proyecto abierto con tareas, seguimiento, Pomodoro, planificación y timeboxing; funciona sin cuenta y ofrece sincronización opcional. [Producto](https://super-productivity.com/). | Relacionar una sesión con una intención o etiqueta ligera. Convertir Atempo en un gestor completo de tareas e integraciones elevaría mucho el alcance. |
| **Stretchly** | Configuración inicial, recordatorios de pausas cortas/largas, omitir o aplazar pausas y comportamiento consciente de inactividad. [Funciones](https://hovancik.net/stretchly/about/). | Las pausas necesitan preferencias y una salida clara. Evitar recordatorios duplicados después de dormir o mientras el usuario ya está descansando. |

### Tres familias de producto

1. **Entender el tiempo:** Rize, RescueTime, Timing, Timemator y ActivityWatch. La captura necesita categorías, correcciones y una explicación de lo que falta.
2. **Organizar sesiones:** Session, Super Productivity y los temporizadores de otras herramientas. El valor está en empezar, mantener una intención y cerrar una sesión con poco esfuerzo.
3. **Reducir interrupciones:** Focus, Freedom y Opal. Aquí aparecen bloqueo, horarios de restricción y modos estrictos, con más permisos y complejidad.

Esta clasificación es una síntesis de las funciones documentadas, no una clasificación oficial de los fabricantes. Atempo ya cubre parte de las dos primeras familias. Recomiendo profundizar en ellas antes de construir un bloqueador.

## 3. Patrones que sí conviene adoptar

### 3.1. La lista de aplicaciones debe reconocerse de un vistazo

Hoy una lista de nombres con el símbolo genérico de aplicación obliga a leer cada fila. La mejora propuesta combina **icono real + nombre + tiempo + categoría**, reutilizando el mismo componente en timeline, rankings y selector de reglas.

macOS permite resolver una aplicación por su bundle identifier y obtener el icono de su archivo con `NSWorkspace`. Es una vía local, sin descargar imágenes ni crear un catálogo remoto. [Documentación de Apple](https://developer.apple.com/documentation/appkit/nsworkspace).

Los iconos de terceros conservan sus colores. El negro y el azul neón pertenecen a la interfaz de Atempo. Para apps desinstaladas habrá un símbolo de reserva; para webs se mantendrá un globo/monograma del dominio en esta etapa. Descargar favicons introduce peticiones a terceros y no encaja con el producto local actual.

### 3.2. Jornada, captura y Pomodoro son tres preferencias distintas

Rize documenta un horario de captura; RescueTime distingue el horario que organiza informes y objetivos de las opciones de monitorización. Esa diferencia es útil para Atempo. [Rize](https://docs.rize.io/automatic-tracking/tracking-overview), [RescueTime](https://help.rescuetime.com/article/454-configuring-your-work-settings).

La propuesta permite:

- Definir días e intervalos de trabajo, incluidos turnos partidos y nocturnos.
- Elegir medir solamente en esa jornada o mientras la captura esté activada.
- Usar el temporizador fuera de la jornada, mostrando si la actividad no se mide.
- Pausar manualmente sin que el siguiente horario reactive la captura por sorpresa.
- Activar una excepción temporal fuera de horario y ver cuándo termina.

Una edición del horario cambia el comportamiento futuro. No debe reinterpretar silenciosamente meses de historial ni inventar actividad que nunca se recogió.

### 3.3. El onboarding debe configurar algo real

El primer valor para un usuario nuevo será **iniciar una sesión con sus preferencias** y, si elige seguimiento, **reconocer sus primeras aplicaciones en el timeline**. No necesita registrarse, declarar su empresa o recorrer un tour de todas las pantallas.

Propuesta: modo de uso → jornada → ritmo del temporizador → apps y privacidad → resumen y comenzar. El modo de solo temporizador omite los pasos de captura. Permisos de navegador y notificaciones se solicitan en contexto y pueden denegarse. Apple recomienda onboarding rápido, interactivo y opcional. [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/onboarding).

Para instalaciones existentes, conservar preferencias y ofrecer configurar la jornada desde Ajustes. No relanzar obligatoriamente el onboarding tras actualizar.

### 3.4. Categorizar debe ser una acción cotidiana

Elegir una aplicación por nombre/icono y cambiar su categoría desde una fila es más accesible que escribir `com.apple.dt.Xcode`. Los hostnames deben poder categorizarse desde sus informes. Esto mantiene al usuario como autoridad: un navegador, YouTube o una herramienta de comunicación pueden servir para trabajo o descanso.

Las reglas actuales son exactas y afectan retrospectivamente a los informes. Ese comportamiento debe explicarse. Si más adelante se admite incluir subdominios, será una opción explícita: `example.com` puede incluir `docs.example.com`, nunca `notexample.com`.

### 3.5. La intención añade contexto con poco coste

Una frase opcional como “preparar propuesta” y un perfil “escritura” o “estudio” permiten revisar para qué se inició una sesión. Session ofrece intención y reflexión; Super Productivity relaciona tareas y foco. [Session](https://www.stayinsession.com/), [Super Productivity](https://super-productivity.com/).

Atempo puede incorporar texto escrito voluntariamente y etiquetas locales. No necesita deducir tareas leyendo ventanas, sincronizar tickets o convertir cada Pomodoro en una entrada facturable.

### 3.6. Las pausas necesitan flexibilidad

La revisión de Albulescu y colaboradores reunió 22 muestras y 2.335 participantes. Encontró efectos pequeños favorables sobre vigor y fatiga, pero el efecto global sobre rendimiento no fue estadísticamente significativo. No establece que 25/5 sea un patrón óptimo universal. [Artículo de PLOS ONE, 2022](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0272460).

Conclusión de diseño: mantener 25/5 como un preset, permitir otros ritmos, aplazar recordatorios y desactivar sonidos. Las pausas no deben presentarse como una garantía de productividad.

## 4. Auditoría de la base actual

Estas observaciones provienen del código del repositorio; no de los competidores. No se modificó ni inspeccionó el historial privado del usuario.

| Área | Estado comprobado en el código | Mejora propuesta |
| --- | --- | --- |
| Onboarding | Una bienvenida con “solo temporizador” o activar seguimiento. [SettingsView.swift](Sources/Atempo/SettingsView.swift). | Flujo ramificado con preferencias, borrador, resumen y permisos contextuales. |
| Iconos | Filas con símbolos genéricos; `UsageRow` contiene id, nombre y segundos. [DashboardView.swift](Sources/Atempo/DashboardView.swift), [Metrics.swift](Sources/AtempoCore/Metrics.swift). | Resolver iconos locales por bundle ID y compartir componente de identidad. |
| Jornada | La captura considera consentimiento, sueño, sesión de usuario y almacenamiento; no horario. [AppModel.swift](Sources/Atempo/AppModel.swift). | Política central con horario, excepciones y motivo de pausa. |
| Preferencias | JSON Codable con clave v1 y decodificación sintetizada. [Preferences.swift](Sources/Atempo/Preferences.swift). | Migración explícita: nuevos campos no opcionales requieren valores de respaldo al leer datos antiguos. |
| Reglas | Identificadores técnicos, selección limitada a apps ya registradas y categorías fijas. [SettingsView.swift](Sources/Atempo/SettingsView.swift), [Activity.swift](Sources/AtempoCore/Activity.swift). | Selector reconocible, búsqueda y edición desde informes; categorías personalizadas más adelante. |
| Estados | Hay estados textuales detallados; la cabecera se basa en `trackingEnabled`, que no implica que se esté midiendo. [AppModel.swift](Sources/Atempo/AppModel.swift), [DashboardView.swift](Sources/Atempo/DashboardView.swift). | Un estado coherente para menú, ventana y ajustes. Distinguir habilitado de capturando. |
| Navegadores | Safari/Chrome/Dia mediante Apple Events, solo foreground y hostnames; sondeo cada dos segundos. [BrowserActivityProvider.swift](Sources/Atempo/BrowserActivityProvider.swift). | Conservar opt-in y fallback a app. Incorporar horario al sondeo y descartar respuestas que llegan tras una pausa. |
| Sesiones | Duración, segmentos y finalización; sin intención o perfil. [Pomodoro.swift](Sources/AtempoCore/Pomodoro.swift). | Metadatos opcionales y compatibles con sesiones antiguas. |
| Informes | Día/semana; foco activo = actividad medida que coincide con temporizador de foco. [Metrics.swift](Sources/AtempoCore/Metrics.swift). | Explicación visible, rangos más amplios y separación entre tiempo planificado, transcurrido y medido. |
| Persistencia | SwiftData sin esquema versionado explícito; sesiones/checkpoint en JSON. [HistoryStore.swift](Sources/Atempo/HistoryStore.swift). | Versionar antes de ampliar modelos persistidos; migración sin reemplazar bases fallidas. |
| Consultas | Se leen todas las sesiones. Ver un periodo antiguo carga actividad desde ese periodo hasta hoy. [HistoryStore.swift](Sources/Atempo/HistoryStore.swift), [AppModel.swift](Sources/Atempo/AppModel.swift). | Consultas limitadas a rangos necesarios y agregados reutilizables antes de informes mensuales. |
| Actualización UI | `AppModel` concentra responsabilidades y publica cambios cada segundo. [AppModel.swift](Sources/Atempo/AppModel.swift). | Separar reloj de presentación, captura, políticas y reportes; actualizar listas por cambios reales. |
| Datos | Exportación CSV y borrado; no restauración/importación ni retención configurable. [HistoryStore.swift](Sources/Atempo/HistoryStore.swift), [Metrics.swift](Sources/AtempoCore/Metrics.swift). | Backup portable y verificado; retención opcional con efecto explicado. |
| Accesibilidad/idioma | UI principalmente en inglés; navegación/VoiceOver tienen verificaciones manuales pendientes. [BACKLOG.md](BACKLOG.md). | Español/inglés, textos locales, teclado y VoiceOver como parte de cada entrega. |

### Dos límites de medición que debemos explicar

**Foreground no equivale a atención.** Atempo observa una aplicación activa y la inactividad del sistema. No conoce comprensión, calidad del trabajo o intención mental. El foco activo actual tampoco comprueba si la aplicación está alineada con una intención.

**Sitios web son un desglose del tiempo del navegador.** No se suman otra vez al total de pantalla. Tiempo manual de reuniones, si se añade, tendrá otro origen y no se convertirá en “pantalla activa”. Cuando no hay detalle web, no se debe mostrar “cero distracciones” o inventar una categoría.

## 5. Viabilidad y decisiones de alcance

| Capacidad | Viabilidad inicial | Decisión |
| --- | --- | --- |
| Iconos de apps | API local de AppKit; sin permiso nuevo de captura. | Próxima entrega. Caché y reserva para apps ausentes. |
| Horarios | Foundation/Calendar + política propia de captura. La complejidad está en límites, zonas horarias y precedencia de pausa. | Próxima entrega, después de migrar preferencias. |
| Onboarding | SwiftUI y preferencias ya existentes. | Próxima entrega con borrador y sin captura previa a terminar. |
| Acciones del sistema | App Intents permite acciones mediante Shortcuts y otras superficies del sistema. | Entrega posterior; verificar el subconjunto compatible con macOS 14. [Apple](https://developer.apple.com/documentation/appintents/app-shortcuts). |
| Calendario | EventKit puede leer eventos, pero el permiso completo concede lectura y escritura; no existe un permiso de solo lectura. | Estudio opcional posterior; implementación sin escritura, permisos explicados con precisión. [Apple](https://developer.apple.com/documentation/eventkit/accessing-the-event-store). |
| Bloqueo web | Safari Web Extensions ofrece mecanismos específicos de extensión/bloqueo y comunicación con app nativa. Eso no prueba soporte equivalente en Chrome o Dia. | Prototipo de viabilidad separado antes de comprometer soporte. [Apple](https://developer.apple.com/documentation/SafariServices/safari-web-extensions). |
| Importar Apple Screen Time | El marketing de otro producto no demuestra una API pública compatible con nuestra distribución y privacidad. | Sin promesa; investigación independiente si se prioriza. |
| IA, nube, equipos | Cambian permisos, almacenamiento, costes y posicionamiento. | Fuera del roadmap comprometido de este producto local. |

La captura de modo privado no se puede excluir de forma universal con los adaptadores actuales. Ninguna propuesta promete detectarla automáticamente sin verificar las APIs de cada navegador. El indicador de pausa seguirá siendo accesible.

## 6. Prioridades recomendadas

No se usa una puntuación RICE ficticia: no tenemos datos de alcance o uso. Se prioriza por valor directo, dependencias técnicas y riesgo para datos/medición. Esfuerzo relativo, no calendario contractual.

| Mejora | Valor esperado | Esfuerzo | Riesgo principal | Orden |
| --- | --- | --- | --- | --- |
| Migración de preferencias y política única | Protege configuración y coherencia de captura | Medio | Pérdida de preferencias / captura fuera de consentimiento | Primero |
| Iconos reales | Reconocimiento inmediato en todas las listas | Pequeño | Rendimiento y apps desaparecidas | Próxima entrega |
| Horario laboral | Control de jornada y privacidad | Medio–alto | Límites, DST, pausas y respuestas asíncronas | Próxima entrega |
| Onboarding con preferencias | Primer uso útil y comprensible | Medio | Permisos prematuros o demasiados pasos | Próxima entrega |
| Categorizar desde apps/informes | Informes más relevantes | Medio | Reglas ambiguas o efecto histórico inesperado | Próxima entrega |
| Intenciones, perfiles y acciones rápidas | Sesiones más útiles y fáciles de iniciar | Medio | Expansión del temporizador/payload | Segunda entrega |
| Informes, metas y backup | Comprensión a largo plazo y control | Medio–alto | Métricas engañosas, consultas grandes o importación | Tercera entrega |
| Bloqueo y calendario | Valor potencial para ciertos usuarios | Alto / por validar | Permisos y compatibilidad | Descubrimiento posterior |

## 7. Posicionamiento recomendado

**Atempo ayuda a organizar sesiones de trabajo y entender el tiempo activo del Mac, con datos locales y control visible de la jornada.**

La propuesta combina identidad visual propia, interfaz nativa, privacidad por defecto y métricas comprensibles. El almacenamiento local también existe en otras herramientas; no es una afirmación de exclusividad. La oportunidad está en que reconocimiento de apps, horarios, sesiones e informes formen un flujo coherente y sencillo.

El primer incremento debe resolver los tres ejemplos pedidos —iconos, jornada y onboarding— junto con las bases que permiten hacerlo sin perder preferencias ni alterar la medición. Las siguientes entregas se detallan en [ROADMAP.md](ROADMAP.md); el estado de trabajo se mantiene en [BACKLOG.md](BACKLOG.md).
