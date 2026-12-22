# Sielio Focus móvil · iPhone primero

El objetivo es que cualquier persona pueda medir su tiempo, elegir distracciones y hacer una pausa sin pagar ni crear una cuenta. Una sesión puede transcurrir lejos de la pantalla. El éxito se mide por el tiempo que la persona decidió proteger. No hay rachas, anuncios, clasificaciones ni penalizaciones.

## Probar en local

Desde la raíz del repositorio, ejecuta `./scripts/dev.sh iphone`. Se abre **Sielio Focus iPhone Dev** en una ventana compacta de Mac Catalyst. Vuelve a ejecutar el comando después de cambiar el código. Con `./scripts/dev.sh` se abren también las pruebas de Mac.

- **Dev · 1 / 5** muestra el paso actual. El total cambia según lo que elijas en el segundo paso. El menú permite saltar a cualquier paso o volver al inicio de la guía.
- **Dev → Repetir onboarding desde cero** crea una sesión de prueba limpia. **Revisar mi ritmo** mantiene los ajustes de la sesión.
- Elige apps de ejemplo o simula el permiso denegado. Cuando el temporizador esté activo, puedes saltar a los últimos cinco segundos y comprobar el final. El historial de prueba se mantiene en memoria. **Simular 45 min de foco en tu Mac** enseña el total combinado sin usar una cuenta.
- Para ejecutar con iOS, abre `Mobile/AtempoMobile.xcodeproj`, selecciona **AtempoDev** y elige un iPhone en Simulator con un entorno de ejecución instalado. La app Dev comparte el código de la interfaz y del temporizador. Los servicios reales de Tiempo en pantalla quedan fuera de esta prueba. **Mis dispositivos** funciona con las sesiones de prueba. Usa una clave distinta de la tuya. Para probar el bloqueo real usa el esquema **Atempo** en un iPhone con firma y permisos.

Para ir directo al inicio, cierra la ventana de iPhone Dev y ejecuta este comando desde la raíz después de compilar. La prueba arranca con 25 minutos, una meta diaria de 2 horas y tres apps de ejemplo. Usa **Dev → Repetir onboarding desde cero** para volver a la guía.

```sh
open -n "build/dev/Sielio Focus iPhone Dev.app" --args -AppleLanguages '(es)' --focus-home
```

## Prototipo para iOS 17+

En la pantalla de inicio puedes elegir la duración y ajustar **Pausar distracciones**. Durante la sesión, el caminante sube la montaña según el tiempo transcurrido. Toca **Foco de hoy** para abrir **Tu día**: el total, la meta y **Mis dispositivos**. La cuenta de Sielio de la suite todavía no está en el iPhone. En la versión para dispositivo también está el informe de Tiempo en pantalla.

Abre `AtempoMobile.xcodeproj` y selecciona el esquema Atempo. El proyecto generado está incluido. Tras cambiar archivos o destinos, regénéralo desde esta carpeta con `xcodegen generate`. El cliente y los informes de sesiones reutilizan Swift y AtempoCore. Para verificar tipos desde la raíz usa `./scripts/check-mobile.sh`. Para comprobar el empaquetado sin firma usa el SDK de dispositivo.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project Mobile/AtempoMobile.xcodeproj -scheme Atempo \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

### Primer uso

La guía empieza con dos respiraciones lentas, que se pueden saltar, y después pregunta cómo quieres mejorar tu foco: una tarea a la vez, bloquear apps, sesiones de calma o temporizadores. Cada opción cambia un ajuste real y añade solo los pasos que necesita. La tarea se escribe antes de empezar y se queda en este iPhone. La guía se puede omitir con **Más tarde**. Para volver a abrirla, toca **Revisar mi ritmo** cuando el temporizador esté en reposo. Al guardar se recuerdan la duración y la preferencia de respiración. El día empieza sin límite. Puedes poner una meta de media hora a doce horas. Al alcanzarla se sugiere descansar sin detener la sesión. Con **Mis dispositivos** se suma también el foco de tu Mac, sin contar dos veces lo simultáneo.

**Guardar y elegir apps** abre el flujo de Tiempo en pantalla. Si deniegas el permiso, el temporizador sigue disponible. Elegir **Solo temporizador** descarta la selección al guardar y conserva los permisos del sistema.

1. Elige 25, 30 o 45 minutos, **Otro** para ajustar de 5 minutos a 3 horas, o **Libre** para que el reloj avance hasta que termines. Una sesión libre olvidada se cierra a las 12 horas. Antes de comenzar puedes cancelar o seguir una respiración guiada de ocho segundos, cuatro al inhalar y cuatro al exhalar. Salir de la pantalla durante esa preparación cancela el inicio.
2. Sin permiso de Tiempo en pantalla puedes usar el temporizador. Con autorización individual, el selector nativo permite escoger apps, categorías y sitios. La selección queda en memoria. El bloqueo se aplica al iniciar el temporizador, tras la respiración si la activaste, y solo si el sistema acepta el horario. Terminar antes retira las restricciones de Atempo. La extensión FocusMonitor limpia la configuración al finalizar el intervalo aunque la app esté cerrada. iOS controla la ejecución y hay que comprobar el momento real del desbloqueo en un dispositivo.
3. El informe UsageReport muestra el total diario filtrado para iPhone dentro de la extensión. No envía información al servidor. Las sesiones propias se conservan localmente y se recortan al guardar. La suma [opcional](../Sync/README.md) de dispositivos solo comparte los intervalos de concentración, la meta diaria y el tipo de dispositivo. Con **Sumar automáticamente** activado lo hace mientras la app está en primer plano. Si una sesión termina con la app cerrada, el Mac la completa cuando vuelves a abrirla.
4. Para probar en un iPhone, configura un equipo de Apple y tres identificadores de paquete disponibles con Family Controls, firma la app y sus dos extensiones e instala en un dispositivo. Para distribuirla, el titular del equipo solicita a Apple la [autorización de distribución para cada destino](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement).

## Pruebas pendientes y siguiente entrega gratuita

- Validar con y sin permiso, revocación, apps imprescindibles, reinicio, cierre forzado, medianoche, viaje, cambio de horario y final anticipado. Revisar VoiceOver, texto grande, modo oscuro, movimiento reducido y el acceso a la propia app si se selecciona una categoría amplia. No presentar el bloqueo como inviolable.
- Añadir desglose local por aplicación, límites diarios elegidos por la persona, horarios recurrentes y una salida de emergencia clara. Medir con usuarios si les ayuda una pausa breve antes de abrir una distracción. Ofrecer también inicio directo, sin guía.
- Antes de publicar, diseñar el icono y los textos en ambos idiomas, revisar la licencia y las condiciones de distribución, firmar los destinos y probar una versión interna. La sincronización requiere un servidor de confianza accesible por HTTPS.
- En Android, comenzar por temporizador, respiración y el mismo contrato para sumar dispositivos. Solicitar permiso de [acceso al uso](https://developer.android.com/reference/android/app/usage/UsageStatsManager) únicamente al activar el informe local. Evaluar por separado el bloqueo voluntario, las excepciones y los requisitos de [Google Play](https://support.google.com/googleplay/android-developer/answer/18977446?hl=en). El acceso a estadísticas por sí solo no bloquea apps. No hay cliente Android todavía.

Apple documenta la [autorización individual](https://developer.apple.com/videos/play/wwdc2022/110336/), el [aislamiento del informe](https://developer.apple.com/documentation/deviceactivity/deviceactivityreport) y las [restricciones regionales de FamilyActivityData](https://developer.apple.com/documentation/familycontrols/familyactivitydata). El diseño internacional evita depender de la exportación de datos de Tiempo en pantalla.
