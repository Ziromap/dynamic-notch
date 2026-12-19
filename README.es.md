<p align="center">
  <img src="docs/icono.png" width="128" height="128" alt="Icono de Dynamic Notch">
</p>

<h1 align="center">Dynamic Notch</h1>

<p align="center">
  La isla dinámica del iPhone, en el notch de tu Mac.<br>
  <a href="../../releases/latest"><b>Descargar la última versión</b></a> · <a href="README.md">English</a>
</p>

<p align="center">
  <img src="docs/hero.gif" width="680" alt="Dynamic Notch se abre y se cierra sobre el notch mostrando la música que suena">
</p>

Una app de barra de menú (sin icono en el Dock) que se funde con el notch y se abre con una animación al hacer clic (o, si lo prefieres, solo con pasar el cursor).

## En acción

**Todas las pestañas:** notas rápidas, música, reloj, calendario y recordatorios, cronómetro, temporizador, portapapeles, estante de archivos y baterías.

<p align="center"><img src="docs/tour.gif" width="680" alt="Recorrido por las pestañas de Dynamic Notch abierto"></p>

**Carátulas:** recorre los álbumes de la lista que suena y haz clic en uno para reproducirlo.

<p align="center"><img src="docs/caratulas.gif" width="680" alt="La vista Carátulas en la pestaña Música, con los álbumes de la lista que suena"></p>

**Actividades en vivo y avisos:** con Dynamic Notch cerrado, la música, el cronómetro y el temporizador siguen a la vista junto al notch. También avisa cuando conectas los AirPods, cuando enchufas el cargador y cuando a un dispositivo le queda poca batería.

<p align="center"><img src="docs/actividades.gif" width="680" alt="Actividades junto al notch y avisos de AirPods, carga y batería baja"></p>

**Arrastra archivos al notch:** guárdalos en el estante para usarlos luego o envíalos por AirDrop.

<p align="center"><img src="docs/soltar.gif" width="680" alt="Zonas para soltar archivos: Estante y AirDrop"></p>

**Tres temas:** Clásico, Desenfoque y Cristal.

<p align="center"><img src="docs/temas.gif" width="680" alt="Dynamic Notch con los temas Clásico, Desenfoque y Cristal"></p>

*Las animaciones usan datos de demostración.*

## Qué hace

- **Música:** portada, controles, barra de progreso, visualizador con los colores de la portada (Música y Spotify), o la vista Carátulas para recorrer los álbumes de la lista.
- **Actividades en vivo junto al notch:** música, cronómetro, temporizador, próximo evento y estante; hasta 3 a la vez, como en iOS.
- **Pestañas:** reloj, calendario y recordatorios, cronómetro, temporizador, portapapeles, estante de archivos (con AirDrop), batería (Mac, AirPods y otros dispositivos), sistema, espejo (cámara) y notas rápidas que se guardan en Notas.
- **Herramientas:** una calculadora para cálculos del día a día y de desarrollo (unidades, divisas, px a rem, hex y operaciones de bits), un cuentagotas que guarda tus colores HEX y crea con uno una paleta de 50 a 1000, cálculos de fechas con relojes del mundo, y códigos QR con tu logo, estilos y colores sacados del logo.
- **Temas:** Clásico (negro), Desenfoque y Cristal (Liquid Glass bajo un degradado negro, como en iOS 27).
- En español o inglés, según el idioma de tu Mac.

## Instalar

1. Descarga `Dynamic-Notch-<versión>.dmg` desde [Releases](../../releases).
2. Ábrelo y arrastra **Dynamic Notch** a la carpeta **Aplicaciones**.
3. Abre la app desde Aplicaciones. La primera vez, macOS dirá que no puede verificarla, porque no está notarizada por Apple. Ve a **Ajustes del Sistema › Privacidad y seguridad**, baja hasta el mensaje sobre Dynamic Notch y pulsa **Abrir de todos modos**. Solo hace falta una vez.

La app se abre sola al iniciar sesión; puedes desactivarlo desde su menú en la barra de menú (un cuadrado con una forma arriba, como el icono de la app), donde también está **Salir**.

**Requisitos:** macOS 15 o posterior, en un Mac con notch. Los temas Desenfoque y Cristal necesitan macOS 26.

## Permisos

Cada permiso se pide solo cuando usas la función que lo necesita:

| Permiso | Para qué |
|---|---|
| Automatización (Música, Spotify, Finder, Notas) | Portada y controles; archivos seleccionados para el estante; guardar notas |
| Grabación de audio del sistema | Mover el visualizador al ritmo de la música. No graba nada |
| Calendarios y Recordatorios | Tu próximo evento y los recordatorios de hoy |
| Cámara | La pestaña Espejo. No graba nada |
| Accesibilidad | Solo si activas cortar y pegar archivos con ⌘X / ⌘V en Finder |

La pestaña Sistema puede liberar espacio borrando cachés que se vuelven a crear solas (navegadores, Xcode, npm…). Siempre te muestra qué va a borrar y te pregunta antes.

Tus datos no salen de tu Mac. La única conexión a internet es para descargar la portada de la canción cuando suena Spotify (Spotify da la portada como enlace).

## Compilar desde el código

Necesitas Xcode o las herramientas de línea de comandos con Swift 6.

```bash
swift build                 # compilar
swift test                  # pruebas
scripts/bundle.sh --install # crear la app e instalarla en Aplicaciones
scripts/bundle.sh --dmg     # crear el DMG para compartir
scripts/qa.sh               # QA completo: termina en APROBADO o RECHAZADO
```

## Privacidad, términos y licencia

- [Política de privacidad](PRIVACY.md): qué usa la app, qué guarda y cómo borrarlo.
- [Términos de uso](TERMS.md)
- [Licencia MIT](LICENSE) para el código. El nombre Dynamic Notch y su ícono quedan reservados (ver los [términos](TERMS.md#t-9)).
- [Historial de cambios](CHANGELOG.md) · [Seguridad](SECURITY.md)
- ¿Dudas o problemas? Abre un tema en [Issues](../../issues).

Dynamic Notch no está afiliada a Apple.

---

**English:** read this page in English in [README.md](README.md), with the animations recorded in English.

Creada por Jarov Dávila.
