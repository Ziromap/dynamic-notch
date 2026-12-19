# Changelog · Historial de cambios

English first; [en español más abajo](#espanol).

## Unreleased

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

### Sin publicar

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

### 0.16

- Icono nuevo.
- La animación del tema Cristal va sincronizada con Dynamic Notch.

### 0.15

- Primera versión pública: música, reloj, calendario, cronómetro, temporizador, portapapeles, Estante, baterías, Sistema, Espejo y Notas.
