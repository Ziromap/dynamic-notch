# Trabajar en Dynamic Notch con un agente de IA

[English](AGENTS.md)

Este archivo es para Claude, Codex, Cursor, Copilot o cualquier otro agente de programación, y para la
persona que lo guía. Léelo antes de cambiar nada. Explica cómo está hecha la app y las reglas que hacen que
una función nueva se vea y se comporte como el resto, para que no tengas que empezar de cero.

Tu propia versión puede tener lo que quieras. Si quieres que un cambio vuelva a este repositorio, tiene que
seguir esta guía. La identidad visual de Dynamic Notch no se cambia en una contribución.

## Qué es la app

Dynamic Notch es una app de la barra de menús de macOS, sin icono en el Dock. Dibuja una forma negra sobre
el notch del MacBook, que crece hasta una tarjeta al pasar el cursor o al hacer clic. En pantallas sin notch
es una píldora pequeña en la barra de menús, oculta en reposo (una zona invisible la hace bajar). La tarjeta tiene pestañas: Música, Reloj,
Calendario, Cronómetro, Temporizador, Portapapeles, Estante, Sistema, Espejo, Notas rápidas, Herramientas y
Ajustes.

- Swift 6 con concurrencia estricta, AppKit y SwiftUI, y Swift Package Manager (sin proyecto de Xcode).
- Sin dependencias de terceros.
- El código conserva su primer nombre, **Isla**: los objetivos `Isla` e `IslaCore` y el identificador
  `local.isla`. No los renombres: los ajustes guardados dependen de ese nombre.

## Estructura

| Ruta | Qué hay |
| --- | --- |
| `Sources/IslaCore` | Lógica pura, sin AppKit ni SwiftUI: geometría, lectores de formatos, cálculos, texto. Todo lo que se pueda probar va aquí. |
| `Sources/Isla` | La app. El panel flotante está en `IslaApp.swift`, el estado en `IslandModel.swift`, la isla y sus pestañas en `IslandView.swift` y `WidgetViews.swift`, los Ajustes en `IslandSettings.swift`, y cada función grande en su propio archivo. |
| `Tests/IslaCoreTests` | Pruebas con Swift Testing (`@Test`, `#expect`), pruebas para cada archivo de `IslaCore`. |
| `scripts/qa.sh` | La comprobación completa. Termina en `APROBADO` o `RECHAZADO`. |
| `scripts/bundle.sh` | Crea la `.app`. Opciones: `--open`, `--install` y `--dmg`. |

## Comandos

```bash
swift build -Xswiftc -warnings-as-errors   # debe compilar sin advertencias
swift test                                 # deben pasar todas las pruebas
scripts/qa.sh                              # debe terminar en APROBADO
swift run Isla                             # ejecutarla (se cierra desde el icono de la barra de menús)
```

Las variables `ISLA_*` abren la app sin empaquetar en un estado concreto, con datos inventados. Por ejemplo,
`ISLA_EXPANDED=1 ISLA_TAB=music ISLA_MUSIC=1 swift run Isla` abre Música con una canción de ejemplo.
`CLAUDE.md` las lista todas. Úsalas para ver tu cambio y para hacer capturas. Nunca hagas capturas con
canciones, archivos, calendario, portapapeles o nombres de dispositivos reales de nadie.

## Cómo trabajamos

1. **El cambio más pequeño que esté completo.** Antes de escribir algo nuevo, reutiliza lo que ya existe.
   Nada de opciones, abstracciones o código «para después» que nadie pidió.
2. **La lógica va en `IslaCore`, con su prueba.** Cada lector de formato, cálculo o regla lleva una prueba
   pequeña.
3. **Compila sin advertencias y pasa `swift test` y `scripts/qa.sh`.** El QA también comprueba que la app no
   se cierra sola, que usa menos del 1 % de CPU en reposo y que no pasa de 150 MB de memoria.
4. **Que otro lo revise.** Una persona o un agente nuevo. Dale el cambio y lo que se pidió, no tu opinión
   sobre el cambio.
5. **Míralo.** Ejecútalo con las variables `ISLA_*` y revisa la isla tanto cerrada como abierta.
6. Los commits, el README, el CHANGELOG y las versiones se escriben primero en inglés, con el español al lado.

## Reglas de la casa

- **Nada trabaja en reposo.** Temporizadores, consultas periódicas y animaciones solo corren mientras se ven.
  Usa la `.task` de la vista, o un `TimelineView` cuyo intervalo se alargue cuando no hay nada que cambie.
- **Se respeta «Reducir movimiento».** Usa `IslandMotion.reduced`, una transición corta y suave, en lugar de resortes.
  Quita también el desenfoque, los cambios de escala y los rebotes.
- **Solo APIs públicas.** Ni frameworks privados ni nada que obligue a desactivar la Protección de
  Integridad del Sistema.
- **La privacidad primero.** Nada sale del Mac salvo que una función lo necesite. Una conexión nueva viene
  desactivada, salvo que la función no pueda funcionar sin ella; siempre se puede desactivar y se documenta
  en `PRIVACY.md`. Sin analítica y sin cuentas.
- **Preguntar antes de actuar.** Borrar algo, cerrar una app o cambiar el sistema siempre lleva dos pasos:
  el botón pregunta primero y después actúa. Al borrar, se manda a la Papelera siempre que se pueda.
- **Dos idiomas.** Todo texto visible usa `tr("español", "English")`, de `Localization.swift`. Ningún texto
  para el usuario se escribe en un solo idioma.
- **Accesibilidad.** Los botones que solo tienen icono llevan `.accessibilityLabel` y `.help`. Los
  interruptores llevan además `.accessibilityValue`.
- **Concurrencia.** El código de interfaz va en `@MainActor` y se compila con la concurrencia estricta de
  Swift 6. No silencies avisos con `@unchecked` ni con
  `nonisolated(unsafe)` sin explicar el motivo.

## Identidad visual: se conserva

La app tiene que verse como una sola pieza. Una función nueva reutiliza esto:

- **La isla es negra.** La forma, su parte superior con la silueta del notch y las esquinas están en
  `IslandShape`. Los temas de Ajustes (Clásico, Desenfoque y Cristal) solo cambian el material. Nada de
  fondos de color, bordes ni formas nuevas para la isla.
- **Blanco sobre negro.** El texto y los iconos son blancos con estas opacidades:
  - 1 para el contenido principal;
  - entre 0,5 y 0,6 para el texto secundario;
  - entre 0,35 y 0,45 para los pies de texto y los títulos de sección;
  - entre 0,08 y 0,12 para el relleno de tarjetas y botones.

  El color solo comunica algo: rojo para peligro o lleno, naranja para un aviso y verde para algo hecho; el rojo también marca hoy en el Calendario.
  La excepción son los colores de la carátula en Música. No se añaden colores de marca.
- **Fuente del sistema e iconos SF Symbols.**
  - Usa `.font(.system(size:weight:))`, normalmente entre 11 y 14 pt en semibold o medium.
  - Un tamaño mayor solo para la cifra principal de una pestaña, como el reloj o el temporizador.
  - Los iconos son siempre SF Symbols, nunca imágenes añadidas.
- **Formas.**
  - Las tarjetas son `RoundedRectangle(cornerRadius: 12, style: .continuous)` con `.white.opacity(0.08)`.
  - Las píldoras y los botones son `Capsule`.
  - Las esquinas son siempre continuas.
- **Piezas ya hechas.** Están en `WidgetViews.swift`, salvo donde se indica:
  - `SectionTitle` y `SectionDivider` para las secciones;
  - `ModeButton` para un interruptor pequeño;
  - `ProgressRing` para un porcentaje;
  - `PillSlider` para un deslizador;
  - `MediaButton` y `RoundButton` para controles grandes;
  - `PressScale` como estilo de todos los botones (en `IslandView.swift`).
- **Movimiento.** Usa `IslandMotion`:
  - `expand` y `collapse` para la forma;
  - `contentIn` y `contentOut` para el contenido;
  - en lo demás, resortes de `response` entre 0,3 y 0,55 y `dampingFraction` entre 0,8 y 0,9.

  El rebote es solo para lo que el usuario lanza o abre. Toda animación se tiene que poder interrumpir:
  nunca bloquees la entrada mientras se anima.
- **Tamaño.** El contenido nunca hace la isla más alta que la altura máxima fijada en Ajustes. Lo que sea
  largo se desplaza por dentro.

Si una función parece necesitar algo que no está en esta lista, déjalo fuera de la contribución y plantéalo
antes en el pull request.

## Añadir una pestaña

1. Añade un caso a `IslandTab` en `IslandModel.swift`, con su `icon` (un SF Symbol) y su `title` (con
   `tr`). Añádelo a `IslandModel.defaultHidden` si no todo el mundo lo necesita.
2. Pon su vista en un archivo propio, o en `WidgetViews.swift` si es pequeña, usando las piezas de arriba.
   Muéstrala desde el `switch` de `ExpandedContent`, en `IslandView.swift`.
3. Si tiene opciones:
   - van en `IslandModel`, guardadas con `UserDefaults`;
   - se muestran en `IslandSettings.swift`;
   - «Restablecer todos los ajustes» también las reinicia.
4. Si la pestaña muestra datos personales, añade un gancho de demostración `ISLA_*` en `QA` (en
   `IslaApp.swift`) y documéntalo en `CLAUDE.md`.
5. Pon la lógica en `IslaCore` con sus pruebas. Después pasa el QA, revísala a la vista y comprueba que
   respeta «Reducir movimiento».

## Proponer un cambio

Abre un pull request con:
- qué hace el cambio;
- capturas hechas con los ganchos `ISLA_*`;
- la salida de `scripts/qa.sh`.

Las versiones, la firma y el número de versión son decisión del mantenedor.
