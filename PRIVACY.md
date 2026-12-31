<a id="privacy-policy"></a>

# Dynamic Notch Privacy Policy

**Effective:** December 18, 2026 · **Last updated:** December 30, 2026 · [Versión en español](#politica-de-privacidad)

This policy explains what information Dynamic Notch uses, why, where it is stored and what you can do about it. It is written to be understood on first read; if anything is unclear, contact us (section 14).

## Contents

1. [Who is responsible and what this covers](#privacy-1)
2. [Summary](#privacy-2)
3. [What information the app uses](#privacy-3)
4. [Why it is used, and on what basis](#privacy-4)
5. [What the app never does](#privacy-5)
6. [Who it is shared with](#privacy-6)
7. [Where it is stored and for how long](#privacy-7)
8. [Security](#privacy-8)
9. [Your rights and how to use them](#privacy-9)
10. [How to delete your data](#privacy-10)
11. [Children](#privacy-11)
12. [Changes to this policy](#privacy-12)
13. [Language](#privacy-13)
14. [Contact](#privacy-14)

<a id="privacy-1"></a>

## 1. Who is responsible and what this covers

Dynamic Notch (the "app") is a free, open-source macOS app made and maintained by Jarov Dávila ("the author", "we"). This policy covers the app and its official downloads on GitHub. It doesn't cover the third-party services the app works with (section 6), which have their own policies.

<a id="privacy-2"></a>

## 2. Summary

- **Your data stays on your Mac.** The app has no accounts, servers of its own, ads, analytics or tracking. The author receives none of your data.
- **Something is only sent when you ask:** files with AirDrop, or a note to the Notes app.
- **AI agents' usage, only if you turn it on:** in the System tab, the app can read the logs Claude Code and Codex keep on your Mac (`~/.claude/projects`, `~/.codex/sessions`). It reads only times, token counts and limits, never your prompts, answers or files, and sends nothing anywhere.
- **The only automatic connections** are the artwork of the song playing in Spotify, from Spotify's servers, and, unless you turn it off, a request to GitHub when it opens and once a day to find out the latest version. When you type a currency in the Tools calculator, it also downloads the day's exchange rates (at most every 12 hours), without sending what you typed. If you turn on lyrics in the Music tab, it looks up the lyrics of the song playing on LRCLIB.net.
- **Each permission is asked for only when you use the feature that needs it,** and you can revoke it anytime in **System Settings › Privacy & Security**.

<a id="privacy-3"></a>

## 3. What information the app uses

Everything is processed on your Mac, while the app is running.

| Feature | Information it uses | What is stored |
|---|---|---|
| Music | Title, artist, album and state of what's playing in Music or Spotify, which those apps announce to the system; with the Automation permission, also the artwork, position and controls, and, in the Covers view, the album, artist and artwork of the other tracks in the playlist that's playing | Nothing: kept in memory while the app runs. Spotify artwork is downloaded from Spotify's own servers, without caching it |
| Visualizer follows the actual sound (off by default) | The level of the sound playing on your Mac, to move the bars (System Audio Recording permission). No audio is recorded or saved | Nothing |
| Calendar and reminders | Your events: today's and tomorrow's, and the week or month you look at (with their location, link and notes, to find the meeting link) and today's and overdue reminders (Calendars and Reminders permission). It only changes a reminder when you mark it done, and only adds the events you write, to a calendar called Dynamic Notch in your iCloud (or on this Mac if you don't use it; with neither, your default calendar). In iCloud, Apple syncs them to your other devices. Clicking an event can open Google Calendar in your browser, or Outlook (its app, or in your browser), if you choose so in Settings; the Google link carries only the day | Which calendars you turned off in the filter, which view you use, whether the month hides its events, and which calendar is its own |
| Clipboard | The last 100 things you copy, to show them to you and search them. Copies that password managers mark as secret are skipped | In memory only: erased when you quit the app. What you pin is saved, unencrypted, in the app's folder in Application Support until you unpin or remove it; so is the whole history if you turn on **Remember the history after quitting** (off by default). Nothing is recorded while the Clipboard tab is hidden |
| Other music apps | The name and icon of the app playing sound, only while the Music tab is open. With the Accessibility permission, its buttons press the Mac's media keys for you | Nothing |
| Keep clear of the app's menus (off by default) | With the Accessibility permission, the position and width of the menus of the app in front, never their text | Nothing |
| Paste directly (off by default) | With the Accessibility permission, the app presses ⌘V for you when you choose a copy. It reads no keys for this | Nothing |
| Shelf | The location of the files you keep on it, and the Finder selection when you use ⌃⌥S or ⌃⌥A (Automation permission). Files are not copied. They're only sent with AirDrop when you ask. When you convert a file, the original is untouched and the copy goes to the app's folder in Application Support (`Dynamic Notch/Conversions`); removing it from the Shelf moves it to the Trash | The list of locations, in the app's preferences, and converted copies until you remove them |
| Tools | What you calculate, the dates you type, the colors you pick with the eyedropper, your palettes, and the text and logo of a QR code | Calculations, dates and the QR text, only in memory while the app is open (a Wi‑Fi password is never saved). Colors (their HEX), palettes, world clocks and QR style, in the app's preferences until you delete them. The QR logo you choose, as a small copy in the app's folder in Application Support until you remove it. The eyedropper is the system's: it doesn't record or save the screen |
| Focus (Timer tab) | How many focus rounds you complete today | Only today's count, in the app's preferences; the next day's replaces it |
| Quick notes | What you type in the Notes tab | The draft, in the app's preferences. It's only sent to the Notes app when you click **Save to Notes**; from there, Notes syncs it according to your iCloud account |
| Mirror | The camera image, only while the tab is open (Camera permission). Nothing is recorded or saved | Nothing |
| Batteries | The battery level of your Mac, and the name and battery of connected or recently used Bluetooth devices | Nothing |
| System | CPU and memory use and the 3 apps using the most memory, while the tab is open (an app only quits when you click **Quit** twice). Keep awake holds off display sleep for the time you pick, through a standard macOS assertion. Free disk space and the size of what can be cleaned: caches that apps rebuild (Brave, Xcode, npm, Figma, Steam and others), Xcode simulators that are no longer usable, iPhone and iPad support files not connected for over 90 days, old Figma versions, and .dmg and .pkg installers in Downloads older than 30 days. It checks when you open the tab (at most every 5 minutes), when you ask, and once a week. It only deletes something after showing it to you and asking | The date of the last check, in the app's preferences, and a log of what was deleted in `~/Library/Logs/LimpiezaMac.log` |
| Cut files with ⌘X (off by default) | While it's on, macOS passes it every key you press (Accessibility permission); the app only acts on ⌘X and ⌘V while Finder is in front and no text is being edited. No key is stored or sent | Nothing |
| Settings | Your preferences: tabs, theme, height and options | In the app's preferences |
| Open at login | The first time you open the app from **Applications**, it adds itself to macOS login items. You can turn this off in **Settings › General** or in **System Settings › General › Login Items** | That you turned it off, in the app's preferences. If macOS doesn't accept the normal registration, the file `~/Library/LaunchAgents/local.isla.login.plist`, which only opens the app and shows as Dynamic Notch under **Allow in the Background**; it's deleted when you turn this off in **Settings › General** |
| New versions | When the app opens and then once a day, it asks GitHub for the number of the latest published version. GitHub receives the request with your IP address and the system's standard identification (the app's name and version and the macOS version), like any web visit; the app sends none of your other data. Turn it off in **Settings › Privacy** or in the welcome | The number of the last version it told you about, and whether you left the option on |

The app's preferences are stored on your Mac, in `~/Library/Preferences/local.isla.plist`.

<a id="privacy-4"></a>

## 4. Why it is used, and on what basis

The app uses this information **only to provide the feature you turn on** (showing what's playing, your next event, your Shelf files, and so on). Because processing happens on your own computer and the author receives nothing, the author doesn't act as a controller of that data. Where a law requires a legal basis, it is your own choice to use the feature and, where relevant, the permission you give it in macOS, which you can withdraw at any time.

<a id="privacy-5"></a>

## 5. What the app never does

- It doesn't sell, rent or share your data.
- It doesn't build profiles or track you across apps or websites.
- It doesn't show ads.
- It doesn't use your data to train artificial intelligence models.
- It doesn't record audio, video or keystrokes.
- It doesn't send crash reports or usage statistics.

<a id="privacy-6"></a>

## 6. Who it is shared with

The author shares your data with no one. The app only talks to these services, and only in these cases:

| Service | When | Its policy |
|---|---|---|
| Spotify | To download the artwork of the song playing in Spotify | Spotify's |
| Apple (AirDrop, Notes and iCloud) | When you send files with AirDrop or save a note to Notes, which syncs it according to your iCloud account | Apple's |
| ExchangeRate-API (open.er-api.com) | To download the day's exchange rates when you type a currency or a plain number in the Tools calculator (at most every 12 hours); the request carries no data of yours | ExchangeRate-API's |
| LRCLIB (lrclib.net) | Only if you turn on lyrics in the Music tab, while that tab is open: it sends the title and artist of the song playing to find its synced lyrics, which are kept in memory only | LRCLIB's |
| GitHub | To look for new versions when the app opens and once a day (unless you turn it off), and when you click the buttons in **Settings › Privacy**, **Settings › About** or the version alert, which open pages in your browser | GitHub's |
| Zoom, Google Meet, Microsoft Teams, Webex and other sites | Only if you click **Join** on a meeting; it opens in your browser or the meeting app | Each service's |

<a id="privacy-7"></a>

## 7. Where it is stored and for how long

Everything is stored on your Mac, never on the author's servers. What the app stores (preferences, the notes draft, the Shelf list, the date of the last disk check) is kept until you delete it (section 10). The clipboard lives in memory only and is gone when you quit the app, except what you pin and, if you turn it on, the history. The cleanup log is kept until you delete it.

<a id="privacy-8"></a>

## 8. Security

Because nothing goes to the author, your data's protection depends mostly on your Mac's security: use a login password and FileVault. The app asks macOS only for the permissions each feature needs, and its source code is public so anyone can review it. Only download it from the official [Releases](https://github.com/Ziromap/dynamic-notch/releases) page.

<a id="privacy-9"></a>

## 9. Your rights and how to use them

Depending on where you live, the law may give you the right to access, correct, delete, object to the use of, and port your data, and to withdraw consent (for example, the GDPR in the European Union, the CCPA in California, or your country's data protection laws). Because your data is only on your Mac, you can exercise all of these rights yourself, right away:

- **Access or export your data:** run `defaults read local.isla` in Terminal.
- **Withdraw a permission:** in **System Settings › Privacy & Security**.
- **Delete it:** follow section 10.

For questions or complaints, contact us (section 14). You can also contact your country's data protection authority.

<a id="privacy-10"></a>

## 10. How to delete your data

1. In **Settings › General**, turn off **Open at login**, then quit Dynamic Notch from its menu in the menu bar.
2. Delete the app from **Applications**.
3. To delete its preferences, notes draft and Shelf list, run in Terminal: `defaults delete local.isla`
4. To delete what you pinned in the clipboard (and its history, if you had it saved), converted copies and the QR logo, move the folder `~/Library/Application Support/Dynamic Notch` to the Trash.
5. If you used the System cleanup, also delete its log: `rm ~/Library/Logs/LimpiezaMac.log`
6. If you deleted the app without first turning off **Open at login**, also delete its launch file: `rm ~/Library/LaunchAgents/local.isla.login.plist`
7. To revoke the permissions you gave it, run `tccutil reset All local.isla`, or remove them by hand in **System Settings › Privacy & Security**.

Files you put on the Shelf are not touched: they stay where they were.

<a id="privacy-11"></a>

## 11. Children

The app isn't directed at children under 13 and collects no data from anyone, including children.

<a id="privacy-12"></a>

## 12. Changes to this policy

If this policy changes, we'll publish the new version in this file with a new date. If the change is significant, we'll also mention it in the app's release notes. The full change history stays in the repository.

<a id="privacy-13"></a>

## 13. Language

This policy is in Spanish and English. If the two versions differ, the Spanish version prevails.

<a id="privacy-14"></a>

## 14. Contact

For privacy questions, requests or complaints, open an issue on [GitHub Issues](https://github.com/Ziromap/dynamic-notch/issues). Don't include personal data in the issue, because it is public.

---

<a id="politica-de-privacidad"></a>

# Política de privacidad de Dynamic Notch

**Vigente desde:** 18 de diciembre de 2026 · **Última actualización:** 30 de diciembre de 2026 · [English above](#privacy-policy)

Esta política explica qué información usa Dynamic Notch, para qué, dónde se guarda y qué puedes hacer con ella. Está escrita para que se entienda a la primera; si algo no queda claro, escríbenos (sección 14).

## Contenido

1. [Quién es responsable y a qué se aplica](#p-1)
2. [Resumen](#p-2)
3. [Qué información usa la app](#p-3)
4. [Para qué se usa y con qué base](#p-4)
5. [Lo que la app nunca hace](#p-5)
6. [Con quién se comparte](#p-6)
7. [Dónde se guarda y cuánto tiempo](#p-7)
8. [Seguridad](#p-8)
9. [Tus derechos y cómo ejercerlos](#p-9)
10. [Cómo borrar tus datos](#p-10)
11. [Menores](#p-11)
12. [Cambios en esta política](#p-12)
13. [Idioma](#p-13)
14. [Contacto](#p-14)

<a id="p-1"></a>

## 1. Quién es responsable y a qué se aplica

Dynamic Notch (la «app») es una app gratuita y de código abierto para macOS, creada y mantenida por Jarov Dávila («el autor», «nosotros»). Esta política se aplica a la app y a sus descargas oficiales en GitHub. No se aplica a los servicios de terceros con los que la app trabaja (sección 6), que tienen sus propias políticas.

<a id="p-2"></a>

## 2. Resumen

- **Tus datos se quedan en tu Mac.** La app no tiene cuentas, servidores propios, anuncios, estadísticas ni seguimiento. El autor no recibe ningún dato tuyo.
- **Solo se envía algo cuando tú lo pides:** archivos por AirDrop o una nota a la app Notas.
- **Uso de agentes de IA, solo si lo activas:** en la pestaña Sistema, la app puede leer los registros que Claude Code y Codex guardan en tu Mac (`~/.claude/projects`, `~/.codex/sessions`). Solo lee horas, cantidades de tokens y límites, nunca tus instrucciones, sus respuestas ni tus archivos, y no envía nada a ninguna parte.
- **Las únicas conexiones automáticas** son la portada de la canción que suena en Spotify, desde los servidores de Spotify, y, si no lo desactivas, una consulta a GitHub al abrirla y una vez al día para saber cuál es la última versión. Cuando escribes una divisa en la calculadora de Herramientas, también descarga las tasas de cambio del día (como mucho cada 12 horas), sin enviar lo que escribiste. Si activas las letras en la pestaña Música, busca la letra de la canción que suena en LRCLIB.net.
- **Cada permiso se pide solo cuando usas la función que lo necesita,** y puedes retirarlo cuando quieras en **Ajustes del Sistema › Privacidad y seguridad**.

<a id="p-3"></a>

## 3. Qué información usa la app

Todo se procesa en tu Mac, mientras la app está abierta.

| Función | Qué información usa | Qué se guarda |
|---|---|---|
| Música | Título, artista, álbum y estado de lo que suena en Música o Spotify, que estas apps anuncian al sistema; con el permiso de Automatización, también la portada, la posición y los controles, y, en la vista Carátulas, el álbum, el artista y la portada de las demás canciones de la lista que suena | Nada: se guarda en memoria mientras la app está abierta. La portada de Spotify se descarga de los servidores de Spotify, sin guardarla en caché |
| Visualizador con el sonido real (desactivado por defecto) | El nivel del sonido que suena en tu Mac, para mover las barras (permiso de Grabación de audio del sistema). No graba ni guarda audio | Nada |
| Calendario y recordatorios | Tus eventos: los de hoy y mañana, y los de la semana o el mes que miras (con su ubicación, enlace y notas, para encontrar el enlace de la reunión) y los recordatorios de hoy y vencidos (permiso de Calendarios y Recordatorios). Solo cambia un recordatorio cuando tú lo marcas como hecho, y solo añade los eventos que tú escribes, en un calendario llamado Dynamic Notch de tu iCloud (o de este Mac si no lo usas; sin ninguno de los dos, en tu calendario predeterminado). En iCloud, Apple los sincroniza con tus otros dispositivos. Al hacer clic en un evento puede abrir Google Calendar en tu navegador, u Outlook (su app o en tu navegador), si lo eliges en Ajustes; el enlace de Google solo lleva el día | Qué calendarios apagaste en el filtro, qué vista usas, si el mes oculta sus eventos y cuál es su calendario |
| Portapapeles | Las últimas 100 cosas que copias, para mostrártelas y que puedas buscarlas. Se omite lo que los gestores de contraseñas marcan como secreto | Solo en memoria: se borran al salir de la app. Lo que fijas se guarda, sin cifrar, en la carpeta de la app en Application Support hasta que lo dejes de fijar o lo quites; también todo el historial si activas **Recordar el historial al salir de la app** (desactivado por defecto). No se registra nada mientras la pestaña Portapapeles está oculta |
| Otras apps de música | El nombre y el icono de la app que suena, solo mientras la pestaña Música está abierta. Con el permiso de Accesibilidad, sus botones pulsan por ti las teclas multimedia del Mac | Nada |
| No tapar los menús de la app (desactivado por defecto) | Con el permiso de Accesibilidad, la posición y el ancho de los menús de la app que usas, nunca su texto | Nada |
| Pegar directamente (desactivado por defecto) | Con el permiso de Accesibilidad, la app pulsa ⌘V por ti cuando eliges una copia. Para esto no lee ninguna tecla | Nada |
| Estante | La ubicación de los archivos que guardas en él, y lo seleccionado en Finder cuando usas ⌃⌥S o ⌃⌥A (permiso de Automatización). No copia los archivos. Solo los envía por AirDrop cuando tú lo pides. Al convertir un archivo, el original no se toca y la copia va a la carpeta de la app en Application Support (`Dynamic Notch/Conversions`); al quitarla del Estante va a la Papelera | La lista de ubicaciones, en las preferencias de la app, y las copias convertidas hasta que las quitas |
| Herramientas | Lo que calculas, las fechas que escribes, los colores que tomas con el cuentagotas, tus paletas, y el texto y el logo de un código QR | Las operaciones, las fechas y el texto del QR, solo en memoria mientras la app está abierta (la contraseña de una Wi‑Fi nunca se guarda). Los colores (su HEX), las paletas, los relojes del mundo y el estilo del QR, en las preferencias de la app hasta que los borras. El logo del QR que eliges, como una copia pequeña en la carpeta de la app en Application Support hasta que lo quitas. El cuentagotas es el del sistema: no graba ni guarda la pantalla |
| Enfoque (pestaña Temporizador) | Cuántos enfoques completas hoy | Solo la cuenta de hoy, en las preferencias de la app; la del día siguiente la sustituye |
| Notas rápidas | Lo que escribes en la pestaña Notas | El borrador, en las preferencias de la app. Solo se envía a la app Notas cuando pulsas **Guardar en Notas**; desde ahí, Notas lo sincroniza según tu cuenta de iCloud |
| Espejo | La imagen de la cámara, solo mientras la pestaña está abierta (permiso de Cámara). No graba ni guarda nada | Nada |
| Baterías | El nivel de batería de tu Mac y el nombre y la batería de los dispositivos Bluetooth conectados o usados hace poco | Nada |
| Sistema | El uso de CPU y memoria y las 3 apps que más memoria usan, mientras la pestaña está abierta (una app solo se cierra si pulsas **Cerrar** dos veces). Mantener despierto evita que la pantalla se apague durante el tiempo que eliges, con una aserción estándar de macOS. El espacio libre del disco y el tamaño de lo que se puede limpiar: cachés que las apps vuelven a crear (Brave, Xcode, npm, Figma, Steam y otras), simuladores de Xcode que ya no sirven, soporte de iPhone y iPad sin conectar desde hace más de 90 días, versiones viejas de Figma e instaladores .dmg y .pkg de Descargas con más de 30 días. Lo revisa al abrir la pestaña (como mucho cada 5 minutos), cuando tú lo pides y una vez por semana. Solo borra algo después de mostrártelo y preguntarte | La fecha de la última revisión, en las preferencias de la app, y un registro de lo borrado en `~/Library/Logs/LimpiezaMac.log` |
| Cortar archivos con ⌘X (desactivado por defecto) | Mientras está activada, macOS le pasa cada tecla que pulsas (permiso de Accesibilidad); la app solo actúa sobre ⌘X y ⌘V cuando Finder está al frente y no hay texto en edición. No guarda ni envía ninguna tecla | Nada |
| Ajustes | Tus preferencias: pestañas, tema, altura y opciones | En las preferencias de la app |
| Abrir al iniciar sesión | La primera vez que abres la app desde **Aplicaciones**, se añade a los ítems de inicio de sesión de macOS. Puedes desactivarlo en **Ajustes › General** o en **Ajustes del Sistema › General › Ítems de inicio** | Que lo desactivaste, en las preferencias de la app. Si macOS no acepta el registro normal, el archivo `~/Library/LaunchAgents/local.isla.login.plist`, que solo abre la app y aparece como Dynamic Notch en **Permitir en segundo plano**; se borra al desactivarlo en **Ajustes › General** |
| Versiones nuevas | Al abrir la app y luego una vez al día, pide a GitHub el número de la última versión publicada. GitHub recibe la petición con tu dirección IP y la identificación estándar del sistema (nombre y versión de la app y versión de macOS), como cualquier visita web; la app no envía ningún otro dato tuyo. Se desactiva en **Ajustes › Privacidad** o en la bienvenida | El número de la última versión avisada y si dejaste la opción activada |

Las preferencias de la app se guardan en tu Mac, en `~/Library/Preferences/local.isla.plist`.

<a id="p-4"></a>

## 4. Para qué se usa y con qué base

La app usa esta información **solo para darte la función que tú activas** (mostrar lo que suena, tu próximo evento, tus archivos del Estante, etc.). Como el tratamiento ocurre en tu propio equipo y el autor no recibe nada, el autor no actúa como responsable de esos datos. Cuando alguna ley exija una base legal, esta es tu propia decisión de usar la función y, en su caso, el permiso que le das en macOS, que puedes retirar en cualquier momento.

<a id="p-5"></a>

## 5. Lo que la app nunca hace

- No vende, alquila ni comparte tus datos.
- No crea perfiles ni te sigue entre apps o sitios web.
- No muestra publicidad.
- No usa tus datos para entrenar modelos de inteligencia artificial.
- No graba audio, vídeo ni pulsaciones de teclas.
- No envía informes de errores ni estadísticas de uso.

<a id="p-6"></a>

## 6. Con quién se comparte

El autor no comparte tus datos con nadie. La app solo se comunica con estos servicios, y solo en estos casos:

| Servicio | Cuándo | Su política |
|---|---|---|
| Spotify | Para descargar la portada de la canción que suena en Spotify | La de Spotify |
| Apple (AirDrop, Notas e iCloud) | Cuando envías archivos por AirDrop o guardas una nota en Notas, que la sincroniza según tu cuenta de iCloud | La de Apple |
| ExchangeRate-API (open.er-api.com) | Para descargar las tasas de cambio del día cuando escribes una divisa o un número solo en la calculadora de Herramientas (como mucho cada 12 horas); la consulta no lleva datos tuyos | La de ExchangeRate-API |
| LRCLIB (lrclib.net) | Solo si activas las letras en la pestaña Música, mientras esa pestaña está abierta: envía el título y el artista de la canción que suena para encontrar su letra sincronizada, que se guarda solo en memoria | La de LRCLIB |
| GitHub | Para buscar versiones nuevas al abrir la app y una vez al día (si no lo desactivas), y cuando pulsas los botones de **Ajustes › Privacidad**, **Ajustes › Acerca de** o del aviso de versión, que abren páginas en tu navegador | La de GitHub |
| Zoom, Google Meet, Microsoft Teams, Webex y otros sitios | Solo si pulsas **Unirse** en una reunión; se abre en tu navegador o en la app de la reunión | La de cada servicio |

<a id="p-7"></a>

## 7. Dónde se guarda y cuánto tiempo

Todo se guarda en tu Mac y nunca en servidores del autor. Lo que la app guarda (preferencias, el borrador de notas, la lista del Estante, la fecha de la última revisión de espacio) se conserva hasta que lo borras (sección 10). El portapapeles vive solo en memoria y desaparece al salir de la app, salvo lo que fijas y, si lo activas, el historial. El registro de la limpieza se conserva hasta que lo borras.

<a id="p-8"></a>

## 8. Seguridad

Como nada sale hacia el autor, la protección de tus datos depende sobre todo de la seguridad de tu Mac: usa una contraseña de inicio de sesión y FileVault. La app pide a macOS solo los permisos que necesita cada función, y su código es público para que cualquiera pueda revisarlo. Descárgala únicamente desde la página oficial de [versiones](https://github.com/Ziromap/dynamic-notch/releases).

<a id="p-9"></a>

## 9. Tus derechos y cómo ejercerlos

Según dónde vivas, la ley puede darte derecho a acceder a tus datos, corregirlos, borrarlos, oponerte a su uso, retirar tu consentimiento y llevarlos a otro servicio (por ejemplo, el RGPD en la Unión Europea, la CCPA en California o las leyes de protección de datos de tu país). Como tus datos están solo en tu Mac, puedes ejercer todos estos derechos tú mismo y de inmediato:

- **Acceder o llevarte tus datos:** ejecuta `defaults read local.isla` en Terminal.
- **Retirar un permiso:** en **Ajustes del Sistema › Privacidad y seguridad**.
- **Borrarlos:** sigue la sección 10.

Si quieres hacer una consulta o una reclamación, escríbenos (sección 14). También puedes acudir a la autoridad de protección de datos de tu país.

<a id="p-10"></a>

## 10. Cómo borrar tus datos

1. En **Ajustes › General**, desactiva **Abrir al iniciar sesión**, y luego sal de Dynamic Notch desde su menú en la barra de menús.
2. Borra la app de **Aplicaciones**.
3. Para borrar sus preferencias, el borrador de notas y la lista del Estante, ejecuta en Terminal: `defaults delete local.isla`
4. Para borrar lo que fijaste en el portapapeles (y su historial, si lo guardabas), las copias convertidas y el logo del QR, mueve a la Papelera la carpeta `~/Library/Application Support/Dynamic Notch`.
5. Si usaste la limpieza de Sistema, borra también su registro: `rm ~/Library/Logs/LimpiezaMac.log`
6. Si borraste la app sin desactivar antes **Abrir al iniciar sesión**, borra también su archivo de inicio: `rm ~/Library/LaunchAgents/local.isla.login.plist`
7. Para retirar los permisos que le diste, ejecuta `tccutil reset All local.isla`, o quítalos a mano en **Ajustes del Sistema › Privacidad y seguridad**.

Los archivos que pusiste en el Estante no se tocan: siguen donde estaban.

<a id="p-11"></a>

## 11. Menores

La app no está dirigida a menores de 13 años y no recoge datos de nadie, tampoco de menores.

<a id="p-12"></a>

## 12. Cambios en esta política

Si esta política cambia, publicaremos la nueva versión en este archivo con una nueva fecha. Si el cambio es importante, también lo diremos en las notas de la versión de la app. El historial completo de cambios queda en el repositorio.

<a id="p-13"></a>

## 13. Idioma

Esta política está en español y en inglés. Si las dos versiones no coinciden, prevalece la española.

<a id="p-14"></a>

## 14. Contacto

Para dudas, solicitudes o reclamaciones sobre privacidad, abre un tema en [Issues de GitHub](https://github.com/Ziromap/dynamic-notch/issues). No incluyas datos personales en el tema, porque es público.

---
