# Changelog · Historial de cambios

English first; [en español más abajo](#espanol).

## 0.24

- **Week, month and year in the Calendar tab,** besides today and tomorrow. The week shows each day's events; the month, colored dots on the days that have something and the events of the one you click, or only the calendar, across the whole island; the year, its twelve months to jump to one. Today is in red, and the Today button brings you back.
- **New events in one phrase:** press + and write "Meeting tomorrow 3 pm" or "Dentist on friday from 9 to 10:30". You see what it understood before creating it, and can undo it.
- **Its own calendar:** those events go to a calendar called Dynamic Notch in your iCloud, so they're on your iPhone too, or on this Mac if you don't use iCloud.
- **Fixed:** with the Blur and Glass themes, the outline fell behind when the island shrank.

## 0.23

- **Several displays:** rest the pointer (or a file you're dragging) at the top centre of another display, like an iPad with Sidecar, and Dynamic Notch moves there. Do the same at the notch to bring it back. Before, it stayed on the notch while the Mac's own display was on.
- **Displays without a notch:** the pill is bigger (88 × 26 pt) and the area that brings it down is almost three times as wide.
- **Music from any app:** when a browser, TIDAL, Podcasts or any other app plays sound, the Music tab shows its name with previous, pause and next (needs the Accessibility permission). macOS doesn't share the title or cover of those apps.
- **Spotify and Music buttons:** if macOS denied the permission, the Music tab now says so with a link to fix it. If you've allowed Accessibility, the buttons work anyway.
- **Keep clear of the app's menus** (Settings › General, off by default): when the menus of the app in front reach the notch, the music or timer beside it hides. On displays without a notch, the area that brings the pill down leaves the menus free.
- **Google Calendar and Outlook:** a button to add your account in System Settings, so its events show up in the Calendar tab, and a choice of where a clicked event opens: Apple Calendar, Google Calendar or Outlook.
- **Choose your calendars:** a filter in the Calendar tab, by account. The ones you turn off aren't listed or announced. Events are split into Today and Tomorrow, each with its calendar's name and color.
- **Currencies by name and sign:** "500 córdobas to dollars", "C$500 to euros", "$10 + $5". Mistype one ("NIIO") and it suggests the right one; with a word several countries share ("pesos") it asks which.

## 0.22

- **Focus (Pomodoro) in the Timer tab:** 25 min + 5 of break, or 50 + 10, for four rounds with a long break at the end. The countdown stays beside the notch, orange while you work and green on a break. Breaks start by themselves; the next round waits until you press Start. Pause, skip the break or end it whenever you want, and see how many rounds you've done today.
- **Clipboard search:** press ⌃⌥V anywhere, type to filter, choose with ↑ ↓ and press ↩. Then paste with ⌘V, or turn on **Paste directly** and it's pasted where you were typing (needs the Accessibility permission; off by default).
- **Pinned items:** keep what you use often. They come first, survive clearing the history and are still there after a restart.
- **Longer clipboard history:** 100 items instead of 12. It's still erased when you quit, unless you turn on **Remember the history after quitting**. Whatever is saved, pins included, stays on your Mac unencrypted, so don't pin passwords.
- Right-click a clipboard item to copy, pin or remove just that one.
- **Fix:** double-clicking a file on the Shelf with ⇧ held opens it without changing your selection.
- Privacy policy: pinned items and saved history, Paste directly, and the daily count of focus rounds.

## 0.21.1

- **Fix:** in the Shelf's list view, the kind of each file ("PNG image", "PDF document") now follows the app's language instead of the system's.

## 0.21

- **Shelf, select several files:** click to select (⇧-click for a range, ⌘A for all), double-click to open. A bar under the files sends the selection with AirDrop, converts it, removes it or deselects it. Dragging a selected file takes the whole selection.
- **Batch conversion:** convert the selection in one go, one file at a time with "Converting 2 of 5…". The copies appear on the Shelf; files already in that format are skipped and noted. The island stays open while it converts.
- **⋯ on each file** (on hover): open, show in Finder, AirDrop, convert to… and remove, the same as right-click.
- **List view:** a button at the top right switches the Shelf between icons and a list with whole names and the kind of file.
- Files give a little when pressed, like the buttons.
- **Fix:** picking an item in a menu with the pointer outside the island no longer closes it before the item runs.

## 0.20.1

- **Displays without a notch:** the pill is now shaped like the iPhone's Dynamic Island (68 × 20 pt) and sits centred in the menu bar. With nothing going on it hides; point at the top centre and it drops down. With music, a timer, Keep awake or a notice it stays in view.
- Its live activities are drawn to the pill's size, and stay centred as it grows under the pointer. A second activity's circle matches the pill.

## 0.20

- **Synced lyrics** in the Music tab (off until you turn them on). The line being sung lights up with a soft sweep that follows the singing, slower on held words, as on iPhone. Scroll through the song with two fingers; it returns to the current line when you stop. Click a line to jump there. Lyrics come from LRCLIB.net.
- **System tab:**
  - **Performance:** CPU and memory, plus the 3 apps using the most memory with a Quit button (click twice).
  - **Keep awake:** 1 h, 2 h or no limit, with a countdown by the second beside the notch.
  - **AI agents** (off until you turn it on): Claude Code's tokens in the current 5-hour block, when it resets and how it compares with your biggest block of the week; Codex's real limit use. Read from their logs on your Mac; nothing is sent.
  - Sections have titles and dividers, and the button at the top right lets you drag them into your order.
- **Shelf:** right-click a file to convert it: images to JPG, PNG, HEIC or PDF, videos to MP4 or M4A audio. The original is untouched.
- **Gestures:** swipe sideways with two fingers on the closed island to skip songs, or down to open it.
- **Displays without a notch:** Dynamic Notch floats as a small pill under the top edge.
- **Notices:** volume changes and the camera or microphone in use show beside the notch, with a slimmer volume bar.
- **Fix:** opening the island with the pointer resting on a tab no longer switches tabs by itself.
- **AGENTS.md:** a guide for people who extend Dynamic Notch with Claude or another agent: structure, house rules and the visual identity to keep.
- Privacy policy: lyrics, AI agents' usage, converted files, Performance and Keep awake.

## 0.19.1

- **Fix: Liquid Glass.** The open island now shows the glass's real edge, with its highlights and lens, in both Blur and Glass themes. Before, the glass was larger than the island, so its edge was cut off and over plain backgrounds the island looked flat black.
- **Fix:** typing in the calculator or the dates tool no longer closes the island; it closes once the pointer really leaves.
- **Quick notes:** the note grows with what you write, up to the maximum height in Settings, then scrolls. A Copy button copies the whole note. "- " at the start of a line becomes a bullet, Return continues the list and Return on an empty bullet ends it.
- **Calculator:** a plain number also shows px ↔ rem and dollars ↔ your currency, each one copyable. Amounts use your region's sign when it's unambiguous (C$, $, €). Settings pills and other bases only show when they apply.
- Privacy policy: exchange rates are also fetched when you type a plain number (at most every 12 hours).
- Terms: a request to credit Dynamic Notch visibly in projects based on it.

## 0.19

- **Tools:** a new tab with four utilities.
  - **Calculator:** everyday and advanced math (functions, percentages, powers, factorials), developer math (hex, binary, bitwise, px ↔ rem with your base size), and conversions of length, weight, temperature, volume, data, energy, speed, area, pressure, time and currencies (the day's exchange rates). Examples show what it understands; the keypad is hidden until you want it.
  - **Colors:** the system eyedropper keeps the HEX of every color you pick, with HEX, RGB, HSL and SwiftUI badges to copy. The island stays open after picking until you move back in and out.
  - **Palettes:** turn a color into a 50–1000 scale (OKLCH), add steps in between, deprecate or remove them, and export to CSS, Tailwind, SwiftUI or JSON.
  - **Date and time:** "today + 45 days", "days until 25/12", "between X and Y", Unix timestamps, plus up to 4 world clocks.
  - **QR codes:** text, links or Wi‑Fi, in square, rounded or dot styles, with your logo (square, rounded or circle, three sizes) and colors that are your own, taken from the logo, or a gradient of the logo's colors. Copy or save as PNG. The island stays open while you choose a file.
- Privacy policy: the Tools row and the exchange-rate service.

## 0.18

- Covers: a new view in the Music tab to flip through the albums of the playlist that's playing (drag, swipe or use the arrows) and click one to play it. Choose it in Settings › Tabs or with the button in the Music tab.
- Fix: the AirPods battery card now updates again after they reconnect.
- The trackpad shows its own icon in the battery list.
- A notice in the Music tab when the Automation permission is missing, saying where to grant it.
- Hardened runtime: the app is signed with only the entitlements it uses (Automation, camera, microphone, calendars).
- Spotify artwork is only downloaded from Spotify's own servers.
- Privacy policy: the Music row now mentions the Covers view.
- Sharper, smaller animations in the README, plus one for Covers.

- Security review before wider distribution: no backdoors, no data sent anywhere but the optional GitHub update check.
- The shipped app ignores the developer test hooks (ISLA_* environment variables).
- System cleanup: installers and old Figma profiles now go to the Trash instead of being deleted, and installers are unticked by default.
- System cleanup no longer triggers the "install developer tools" prompt on Macs without Xcode.
- Hiding the Clipboard tab now stops recording and clears the history.
- Privacy policy, terms, changelog and README are now English first, with Spanish available.

## 0.17

- Settings in sections: General, Appearance, Tabs, Privacy and About.
- App language: Spanish, English or the Mac's.
- Dynamic Notch tells you when there's a new version (can be turned off).
- A welcome the first time it opens.
- Dynamic Notch opens with a click, with haptic feedback, and grows 10% on hover. You can switch back to opening on hover alone.
- The Settings tab also opens on hover.
- About, grouped, with the app icon, @Ziromap and a "Star the project on GitHub" button.
- Haptic feedback as it grows and opens (can be turned off).
- "Show the welcome again" at the end of General.
- Privacy policy, terms of use and MIT license.
- Fix: "Open at login" wouldn't turn on if a record from the version called Isla was left.
- Fix: Settings content no longer jumps when switching sections.

## 0.16

- New icon.
- The Glass theme animation is in sync with Dynamic Notch.

## 0.15

- First public version: music, clock, calendar, stopwatch, timer, clipboard, Shelf, batteries, System, Mirror and Notes.

---

<a id="espanol"></a>

## Español

## 0.24

- **Semana, mes y año en la pestaña Calendario,** además de hoy y mañana. La semana muestra los eventos de cada día; el mes, puntos de color en los días que tienen algo y los eventos del que pulses, o solo el calendario, a todo lo ancho; el año, sus doce meses para saltar a uno. Hoy va en rojo, y el botón Hoy te trae de vuelta.
- **Eventos nuevos en una frase:** pulsa + y escribe «Reunión mañana 3 pm» o «Dentista el viernes de 9 a 10:30». Ves lo que entendió antes de crearlo, y puedes deshacerlo.
- **Su propio calendario:** esos eventos van a un calendario llamado Dynamic Notch en tu iCloud, así que también están en tu iPhone, o en este Mac si no usas iCloud.
- **Corregido:** con los temas Desenfoque y Cristal, el borde se quedaba atrás cuando la isla encogía.

## 0.23

- **Varias pantallas:** deja el puntero (o un archivo que arrastres) arriba al centro de otra pantalla, como un iPad con Sidecar, y Dynamic Notch pasa ahí. Haz lo mismo en el notch para traerlo de vuelta. Antes se quedaba en el notch mientras la pantalla de la Mac estuviera encendida.
- **Pantallas sin notch:** la píldora es más grande (88 × 26 pt) y la zona que la hace bajar es casi el triple de ancha.
- **Música de cualquier app:** cuando suena un navegador, TIDAL, Podcasts u otra app, la pestaña Música muestra su nombre con anterior, pausa y siguiente (necesita el permiso de Accesibilidad). macOS no comparte el título ni la portada de esas apps.
- **Botones de Spotify y Música:** si macOS negó el permiso, la pestaña Música lo dice y te lleva a arreglarlo. Si diste el de Accesibilidad, los botones funcionan igual.
- **No tapar los menús de la app** (Ajustes › General, apagado al inicio): cuando los menús de la app llegan al notch, la música o el temporizador se esconden. En pantallas sin notch, la zona que hace bajar la píldora deja libres los menús.
- **Google Calendar y Outlook:** un botón para añadir tu cuenta en Ajustes del Sistema, con lo que sus eventos aparecen en la pestaña Calendario, y puedes elegir dónde se abre un evento: Calendario de Apple, Google Calendar u Outlook.
- **Elige tus calendarios:** un filtro en la pestaña Calendario, por cuenta. Los que apagas no se listan ni avisan. Los eventos se separan en Hoy y Mañana, cada uno con el nombre y el color de su calendario.
- **Divisas por nombre y símbolo:** «500 córdobas a dólares», «C$500 a euros», «$10 + $5». Si escribes mal una («NIIO»), sugiere la correcta; si el nombre lo comparten varios países («pesos»), pregunta cuál.

## 0.22

- **Enfoque (Pomodoro) en la pestaña Temporizador:** 25 min + 5 de descanso, o 50 + 10, en cuatro rondas con un descanso largo al final. La cuenta atrás se ve junto al notch, naranja mientras trabajas y verde al descansar. Los descansos empiezan solos; la siguiente ronda espera a que pulses Empezar. Puedes pausar, saltar el descanso o terminar cuando quieras, y ver cuántos enfoques llevas hoy.
- **Búsqueda en el Portapapeles:** pulsa ⌃⌥V desde cualquier app, escribe para filtrar, elige con ↑ ↓ y pulsa ↩. Después pega con ⌘V, o activa **Pegar directamente** y se pega donde estabas escribiendo (necesita el permiso de Accesibilidad; desactivado por defecto).
- **Elementos fijados:** guarda lo que usas a menudo. Salen primero, no se borran con el historial y siguen ahí al reiniciar la app.
- **Historial del Portapapeles más largo:** 100 elementos en vez de 12. Se sigue borrando al salir, salvo que actives **Recordar el historial al salir de la app**. Lo que se guarda, incluido lo fijado, queda en tu Mac sin cifrar, así que no fijes contraseñas.
- Clic secundario en un elemento del Portapapeles para copiar, fijar o quitar solo ese.
- **Arreglo:** hacer doble clic en un archivo del Estante con ⇧ pulsada lo abre sin cambiar tu selección.
- Política de privacidad: lo fijado y el historial guardado, Pegar directamente y la cuenta diaria de enfoques.

## 0.21.1

- **Arreglo:** en la vista de lista del Estante, el tipo de cada archivo («Imagen PNG», «Documento PDF») sigue el idioma de la app y no el del sistema.

## 0.21

- **Estante, selecciona varios archivos:** clic para seleccionar (⇧-clic para un rango, ⌘A para todos) y doble clic para abrir. Una barra bajo los archivos envía la selección por AirDrop, la convierte, la quita o la deselecciona. Al arrastrar un archivo seleccionado te llevas toda la selección.
- **Conversión en lote:** convierte la selección de una vez, archivo a archivo, con «Convirtiendo 2 de 5…». Las copias aparecen en el Estante; los archivos que ya están en ese formato se saltan y se avisa. La isla sigue abierta mientras convierte.
- **⋯ en cada archivo** (al pasar el cursor): abrir, mostrar en Finder, AirDrop, convertir a… y quitar, igual que el clic secundario.
- **Vista de lista:** un botón arriba a la derecha cambia el Estante entre iconos y una lista con el nombre completo y el tipo de archivo.
- Los archivos ceden un poco al pulsarlos, como los botones.
- **Arreglo:** elegir una opción de un menú con el cursor fuera de la isla ya no la cierra antes de que la opción se ejecute.

## 0.20.1

- **Pantallas sin notch:** la píldora tiene ahora la forma de la Dynamic Island del iPhone (68 × 20 pt) y queda centrada en la barra de menús. Si no pasa nada se oculta; al acercar el puntero arriba al centro, baja. Con música, un temporizador, Mantener despierto o un aviso se queda a la vista.
- Sus actividades se dibujan a la medida de la píldora y quedan centradas al crecer bajo el puntero. El círculo de una segunda actividad tiene su mismo tamaño.

## 0.20

- **Letras sincronizadas** en la pestaña Música (apagadas hasta que las actives). La línea que se canta se ilumina con un barrido suave que sigue el canto, más lento en las palabras alargadas, como en el iPhone. Recorre la canción con dos dedos; al soltar vuelve a la línea actual. Haz clic en una línea para saltar a ella. Las letras vienen de LRCLIB.net.
- **Pestaña Sistema:**
  - **Rendimiento:** CPU y memoria, y las 3 apps que más memoria usan con un botón Cerrar (dos clics).
  - **Mantener despierto:** 1 h, 2 h o sin límite, con una cuenta atrás por segundos junto al notch.
  - **Agentes de IA** (apagado hasta que lo actives): los tokens de Claude Code en el bloque de 5 horas actual, cuándo se reinicia y cómo va frente a tu bloque más alto de la semana; el uso real del límite de Codex. Se lee de sus registros en tu Mac; no se envía nada.
  - Las secciones tienen títulos y separadores, y el botón de arriba a la derecha te deja ordenarlas arrastrando.
- **Estante:** clic derecho en un archivo para convertirlo: imágenes a JPG, PNG, HEIC o PDF, y vídeos a MP4 o a audio M4A. El original no se toca.
- **Gestos:** desliza con dos dedos de lado sobre la isla cerrada para cambiar de canción, o hacia abajo para abrirla.
- **Pantallas sin notch:** Dynamic Notch flota como una pequeña píldora bajo el borde superior.
- **Avisos:** los cambios de volumen y la cámara o el micrófono en uso aparecen junto al notch, con una barra de volumen más estrecha.
- **Arreglo:** abrir la isla con el puntero quieto sobre una pestaña ya no cambia de pestaña solo.
- **AGENTS.md:** una guía para quien amplíe Dynamic Notch con Claude u otro agente: estructura, reglas de la casa y la identidad visual que hay que respetar.
- Política de privacidad: letras, uso de agentes de IA, archivos convertidos, Rendimiento y Mantener despierto.

## 0.19.1

- **Arreglo: Liquid Glass.** La isla abierta muestra ahora el borde real del cristal, con sus reflejos y su efecto de lente, en los temas Desenfoque y Cristal. Antes el cristal era más grande que la isla: su borde quedaba recortado y, sobre fondos lisos, la isla se veía negra y plana.
- **Arreglo:** escribir en la calculadora o en la utilidad de fechas ya no cierra la isla; se cierra cuando el puntero sale de verdad.
- **Notas rápidas:** la nota crece con lo que escribes, hasta la altura máxima de Ajustes, y luego hace scroll. Un botón Copiar copia la nota entera. «- » al principio de una línea se convierte en viñeta, Return continúa la lista y Return en una viñeta vacía la termina.
- **Calculadora:** un número solo muestra también px ↔ rem y dólares ↔ tu moneda, cada uno para copiar. Las cantidades usan el signo de tu región cuando no es ambiguo (C$, $, €). Las píldoras de ajustes y las otras bases solo aparecen cuando aplican.
- Política de privacidad: las tasas de cambio también se descargan al escribir un número solo (como mucho cada 12 horas).
- Términos: se pide dar crédito visible a Dynamic Notch en los proyectos basados en ella.

## 0.19

- **Herramientas:** una pestaña nueva con cuatro utilidades.
  - **Calculadora:** cálculos sencillos y avanzados (funciones, porcentajes, potencias, factoriales), de desarrollo (hex, binario, operaciones de bits, px ↔ rem con tu tamaño base) y conversiones de longitud, peso, temperatura, volumen, datos, energía, velocidad, área, presión, tiempo y divisas (tasas del día). Los ejemplos muestran lo que entiende; el teclado queda oculto hasta que lo quieras.
  - **Colores:** el cuentagotas del sistema guarda el HEX de cada color que tomas, con badges HEX, RGB, HSL y SwiftUI para copiar. La isla sigue abierta tras tomar un color hasta que entras y vuelves a salir.
  - **Paletas:** convierte un color en una escala de 50 a 1000 (OKLCH), añade pasos intermedios, deprécalos o quítalos, y expórtala a CSS, Tailwind, SwiftUI o JSON.
  - **Fecha y hora:** «hoy + 45 días», «días hasta 25/12», «entre X y Y», timestamps Unix, y hasta 4 relojes del mundo.
  - **Códigos QR:** texto, enlaces o Wi‑Fi, con estilo de cuadros, redondos o puntos, tu logo (cuadrado, redondeado o círculo, en tres tamaños) y colores propios, sacados del logo o en degradado con los colores del logo. Cópialo o guárdalo como PNG. La isla sigue abierta mientras eliges un archivo.
- Política de privacidad: la fila de Herramientas y el servicio de tasas de cambio.

## 0.18

- Carátulas: una vista nueva en la pestaña Música para recorrer los álbumes de la lista que suena (arrastra, desliza o usa las flechas) y hacer clic en uno para reproducirlo. Se elige en Ajustes › Pestañas o con el botón de la pestaña Música.
- Corrección: la tarjeta de batería de los AirPods vuelve a actualizarse cuando se reconectan.
- El trackpad tiene su propio icono en la lista de baterías.
- Un aviso en la pestaña Música cuando falta el permiso de Automatización, que indica dónde darlo.
- Hardened runtime: la app se firma solo con los permisos que usa (Automatización, cámara, micrófono, calendarios).
- La portada de Spotify solo se descarga de los servidores de Spotify.
- Política de privacidad: la fila de Música menciona la vista Carátulas.
- Animaciones del README más nítidas y ligeras, y una nueva de Carátulas.

- Revisión de seguridad antes de distribuirla: sin puertas traseras y sin enviar datos a ningún sitio, salvo la búsqueda opcional de versiones en GitHub.
- La app empaquetada ignora los ganchos de prueba (variables de entorno ISLA_*).
- Limpieza de Sistema: los instaladores y los perfiles viejos de Figma van a la Papelera en lugar de borrarse, y los instaladores vienen desmarcados.
- La limpieza ya no hace aparecer el aviso de «instalar herramientas de desarrollo» en Macs sin Xcode.
- Ocultar la pestaña Portapapeles deja de registrar y vacía el historial.
- Política de privacidad, términos, historial y README en inglés primero, con el español disponible.

## 0.17

- Ajustes por secciones: General, Apariencia, Pestañas, Privacidad y Acerca de.
- Idioma de la app: español, inglés o el del Mac.
- Aviso en Dynamic Notch cuando hay una versión nueva (se puede desactivar).
- Bienvenida la primera vez que se abre.
- Dynamic Notch se abre con un clic, con respuesta háptica, y crece un 10 % al pasar el cursor. Se puede volver a abrir solo con el cursor.
- La pestaña Ajustes también se abre al pasar el cursor.
- Acerca de, ordenado en grupos, con el ícono de la app, @Ziromap y el botón «Valora el proyecto en GitHub».
- Respuesta háptica al crecer y al abrirse (se puede apagar).
- «Ver la bienvenida otra vez» al final de General.
- Política de privacidad, términos de uso y licencia MIT.
- Arreglo: «Abrir al iniciar sesión» no se activaba si quedaba un registro de la versión llamada Isla.
- Arreglo: el contenido de Ajustes ya no salta al cambiar de sección.

## 0.16

- Icono nuevo.
- La animación del tema Cristal va sincronizada con Dynamic Notch.

## 0.15

- Primera versión pública: música, reloj, calendario, cronómetro, temporizador, portapapeles, Estante, baterías, Sistema, Espejo y Notas.
