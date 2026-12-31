# Dynamic Notch (antes Isla)

Lee primero [AGENTS.md](AGENTS.md): estructura, reglas de la casa e identidad visual que todo cambio debe respetar.

Réplica de la isla dinámica para el notch de un MacBook Air M3 (macOS 27, pantalla LCD).
App de barra de menú (sin icono en el Dock) que dibuja una forma negra sobre el notch y
se expande con animación al pasar el cursor.

**MVP por fases:** 1) isla base · 2) batería · 3) música · 4) pulido (pantalla completa, ajustes).

## Comandos

- Compilar: `swift build`
- Pruebas: `swift test`
- Ejecutar: `swift run Isla` (salir desde el icono de la barra de menú)
- Ejecutar ya expandida (para capturas): `ISLA_EXPANDED=1 swift run Isla`
- Empaquetar como app: `scripts/bundle.sh --open` (en `build/`) · instalar en Aplicaciones: `scripts/bundle.sh --install` · DMG para compartir: `scripts/bundle.sh --dmg`
- El código conserva el nombre interno Isla (objetivos `Isla` e `IslaCore`, identificador `local.isla` para no perder ajustes); el nombre visible es Dynamic Notch.
- Ganchos de QA (variables de entorno, solo con el binario sin empaquetar): `ISLA_EXPANDED`, `ISLA_TAB=clock|music|calendar|stopwatch|timer|clipboard|shelf|battery|mirror|notes|tools|settings`, `ISLA_TOOLS=calculator|result|number|colors|palette|dates|dates-result|qr` (Herramientas con datos de ejemplo, sin guardar) + `ISLA_QR_LOGO=ruta` (un logo solo en memoria), `ISLA_EXPRESSION=texto` (con `ISLA_TOOLS=calculator`, esa operación escrita), `ISLA_OTHER` (Música con otra app sonando, inventada), `ISLA_MENUS=puntos` (finge que los menús de la app llegan hasta ahí), `ISLA_TOOLS_TOUR=segundos` (recorre Calculadora, Colores, Fecha y QR con datos de ejemplo, sin tomar el teclado; junto con `ISLA_TOOLS=result`), `ISLA_NOTE=texto` (una nota de ejemplo; se guarda en `quickNote`, bórrala después),
  `ISLA_LYRICS` (letras activadas en Música; se guarda en `lyrics`, bórrala después), `ISLA_PERF` (CPU, memoria y apps de ejemplo en Sistema), `ISLA_ARRANGE` (Sistema en modo ordenar, con `ISLA_TAB=battery`), `ISLA_AI` (uso de Claude Code y Codex de ejemplo; la sección se muestra con `defaults write Isla agentUsage -bool true`, bórrala después), `ISLA_AWAKE=minutos` (Mantener despierto activo), `ISLA_FLOAT` (la píldora de una pantalla sin notch; en reposo está oculta: añade `ISLA_PEEK` o una actividad para verla), `ISLA_STOPWATCH`, `ISLA_TIMER`, `ISLA_FOCUS=work|rest|paused|waiting|alert` (una sesión de Enfoque de ejemplo, sin guardar nada), `ISLA_MUSIC`, `ISLA_CLIPBOARD` (`=pick` o `=pick:texto` muestra la búsqueda, sin tomar el teclado), `ISLA_CLIPBOARD_FILE=ruta` (dónde guardar lo fijado; sin ella, el binario suelto no guarda nada), `ISLA_CALENDAR` (`=filter` abre el filtro de calendarios con uno apagado, `=week|month|year` esa vista, `=month-only` el mes sin los eventos al lado (`-toggle` los oculta y muestra cada 2 s), `=empty` la lista sin eventos, `=add` un evento a medio escribir, `=month-add` ambos, `=month-turn` pasa de página cada 2 s (también `week-turn`, `year-turn`); sin guardar ni tomar el teclado), `ISLA_STORAGE`, `ISLA_DEMO=airpods|charging|low|battery|volume|camera|mic` (con `ISLA_CHARGE=segundos`, battery empieza sin cargar y luego se conecta), `ISLA_SHELF=ruta:ruta` (con `ISLA_SHELF_SELECT=n`, los n primeros seleccionados, y `ISLA_SHELF_CONVERT=jpg|png|heic|pdf|mp4|m4a`, los convierte en lote a los 3 s: las copias quedan en `~/Library/Application Support/Dynamic Notch/Conversions`, bórralas después; guarda `shelfPaths` y `shelfTipSeen`, bórralos después), `ISLA_DROP`, `ISLA_SETTINGS`, `ISLA_SECTION=general|appearance|tabs|privacy|about`, `ISLA_SECTION_CYCLE=privacy,about`, `ISLA_CYCLE`, `ISLA_THEME=blur|glass`, `ISLA_COVERS` (la vista de carátulas en la pestaña Música), `ISLA_TOUR=segundos` (recorre las pestañas, sin Espejo), `ISLA_DEMO_DELAY=segundos`, `ISLA_UPDATE=0.99` (finge una versión nueva, sin preguntar a GitHub), `ISLA_WELCOME` (fuerza la bienvenida), `ISLA_PEEK` (la isla cerrada crecida, como bajo el cursor), `ISLA_CLICK=segundos` (crece y se abre con un clic, para el video; con `ISLA_TAB` abre esa pestaña y se cierra tras `ISLA_CLICK_HOLD` s), `ISLA_TOUR_TABS=music,shelf:2,…` (el orden del recorrido; `:2` = dos turnos), `ISLA_PROMO=music|clipboard|calculator|colors|qr|system|mirror|tools` (una escena del video, con guion y datos inventados, sin teclado ni portapapeles; espera `ISLA_DEMO_DELAY` s; en `clipboard`, `ISLA_PROMO_IMAGES=ruta:ruta`; en `qr` y `tools`, `ISLA_PROMO_LOGOS=ruta:ruta`; guarda ajustes de QR, `lyrics`, `coverFlow` y, si las tasas tienen más de 12 h, `fxRates`, `fxDate` y `fxFetched`: restáuralos después), `ISLA_MIRROR=carpeta` (imágenes en lugar de la cámara, que no se enciende), `ISLA_COPIED=segundos` («Copiado» en una tarjeta, sin tocar el portapapeles), `ISLA_DRAG=segundos` + `ISLA_DRAG_FILE=ruta` (un archivo arrastrado: AirDrop, luego Estante; `ISLA_DRAG_HOLD` s y se cierra)
- QA completo: `scripts/qa.sh` → termina en `APROBADO` o `RECHAZADO` (código de salida 0/1)

## Estructura

- `Sources/IslaCore`: lógica pura sin AppKit (geometría del notch). Todo lo que se pueda probar va aquí.
- `Sources/Isla`: app (AppKit + SwiftUI): ventana flotante y vista de la isla.
- `Tests/IslaCoreTests`: pruebas con Swift Testing.

## Convenciones

- Swift 6 con concurrencia estricta; código de interfaz en `@MainActor`.
- Sin dependencias externas salvo que no haya alternativa en el sistema.
- Nada de trabajo continuo en reposo: los temporizadores y animaciones solo corren mientras se ven.
- Respetar "Reducir movimiento" de Accesibilidad.

## Terminado =

- `scripts/qa.sh` da APROBADO (compila sin advertencias, pruebas verdes, no se cierra, CPU en reposo < 1 %, memoria < 150 MB).
- Las capturas muestran la isla alineada con el notch, contraída y expandida.
- Ningún hallazgo grave de la revisión independiente queda abierto.
