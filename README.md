<p align="center">
  <img src="docs/icon.png" width="160" alt="Icono de Entornos">
</p>

<h1 align="center">Entornos</h1>

<p align="center">
  Tu mesa de trabajo, de un clic.<br>
  Abre un conjunto de apps con cada ventana en su pantalla, su escritorio y su sitio.
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇︎ Descargar la última versión</b></a>
</p>

<p align="center">
  <img src="docs/modal.png" width="880" alt="Ventana de Entornos: los entornos a la izquierda y, a la derecha, las pantallas con sus escritorios y las apps de cada uno">
</p>

<p align="center"><sub>La captura usa pantallas y entornos inventados.</sub></p>

---

## Qué hace

1. Deja tus apps como las quieres: cada ventana en su pantalla y en su escritorio.
2. Abre Entornos y crea un entorno con lo que tienes abierto. Si luego cambias algo, **Grabar entorno** lo actualiza.
3. Otro día, abre Entornos, elige el entorno y pulsa **Abrir**. La app abre lo que falte, lleva cada ventana a su sitio y cierra las apps que no son del entorno.

- **Entornos con nombre.** Tantos como quieras: uno para escribir, otro para grabar, otro para reuniones.
- **Monitores en pestañas.** Cada combinación de pantallas es una pestaña, y la conectada se detecta sola. Un entorno guarda un reparto por pestaña: el de casa con todos los monitores, el del portátil solo. Con una combinación nueva, la app propone un reparto y tú lo corriges. También puedes elegir otra pestaña: si sus pantallas están conectadas, el entorno se abre solo en ellas y las demás no se tocan.
- **Recolocar pantallas.** Un botón sobre el mapa abre los Ajustes del Sistema en el panel donde se arrastran las pantallas para cambiarlas de sitio.
- **Reparto a mano.** El mapa dibuja cada pantalla con sus escritorios. Las apps se arrastran de un escritorio a otro; un clic en una ajusta su posición, las páginas y el perfil del navegador o la carpeta del Finder; el «+» de cada escritorio añade una app.
- **Los escritorios justos.** Cada entorno recuerda cuántos escritorios tiene cada pantalla. Al abrirlo, la app crea los que faltan y cierra los que sobran. En el mapa se cambian con el «−» y el «+» que salen al pasar el ratón por una pantalla.
- **Un entorno no cambia solo.** Es lo que grabaste. Puedes abrir después más apps y más escritorios: el entorno sigue igual, y «Abrir» vuelve a él desde cualquier estado. Solo cambia cuando pulsas «Grabar entorno», lo grabas como entorno nuevo o lo editas en el mapa.
- **Cierra las apps que no son del entorno.** Un entorno recuerda qué apps estaban abiertas al grabarlo, tengan ventana o no. Al abrirlo, la app pide a las demás que se cierren, como hace el Dock: la que tenga cambios sin guardar pregunta antes, y la app no la fuerza. Nunca cierra el Finder, ni las apps de la barra de menús, ni las que tienen ventanas en una pantalla que la pestaña no usa.
- **No cierra ventanas sueltas.** Una ventana de más de una app del entorno sigue abierta; solo cambia de escritorio si el suyo sobra.

Mientras coloca las ventanas, la app usa el ratón y el teclado unos segundos: no los toques. **Esc** lo para, y también cerrar su ventana.

## Qué reabre dentro de cada app

| App | Qué recuerda |
|---|---|
| Chrome, Brave y Edge | Las pestañas de cada ventana y su perfil |
| Finder | La carpeta de cada ventana |
| OBS | La escena marcada |
| Claude | La conversación o la sesión abierta |
| Las demás | La ventana, con su pantalla, escritorio y posición. El contenido lo decide la propia app |

## Requisitos

- macOS 13 Ventura o posterior, en Mac con Apple silicon o Intel. Probada solo en macOS 26.
- En **Ajustes del Sistema › Escritorio y Dock › Mission Control**, activado «Las pantallas tienen Spaces separados». Viene activado de serie.
- En **Ajustes del Sistema › Teclado › Funciones rápidas de teclado › Mission Control**, activadas «Moverse un espacio a la izquierda» y «a la derecha». Vienen activadas de serie.
- En **Ajustes del Sistema › Escritorio y Dock › Mission Control**, desactivado «Reordenar Spaces automáticamente según el uso más reciente». Si no, los escritorios cambian de orden.

## Instalación

1. Descarga `Entornos-<versión>.dmg` desde [Releases](../../releases/latest).
2. Ábrelo y arrastra **Entornos** a la carpeta **Aplicaciones**.
3. Abre la app. La primera vez, macOS muestra un aviso (ver abajo).

### Primera apertura: aviso de macOS

Entornos todavía no está firmada con un certificado de desarrollador de Apple, así que macOS la bloquea la primera vez:

1. Intenta abrirla y pulsa **Aceptar** en el aviso. No pulses «Trasladar a la Papelera».
2. Ve a **Ajustes del Sistema › Privacidad y seguridad** y baja hasta **Seguridad**.
3. Junto al mensaje sobre «Entornos», pulsa **Abrir igualmente** y confirma con tu contraseña o Touch ID.

A partir de ahí se abre con normalidad. La imagen de disco trae estos pasos en «Primeros pasos».

### Permisos

macOS los pide la primera vez que hacen falta:

- **Accesibilidad**, para mover ventanas y cambiar de escritorio. Sin él la app no puede colocar nada. La app abre esa lista en Ajustes del Sistema y pone debajo su ficha: arrástrala a la lista y activa su interruptor.
- **Automatización** del navegador y del Finder, para leer y reabrir sus pestañas y carpetas.

La app no pide grabar la pantalla ni se conecta a internet, salvo para buscar actualizaciones.

Al no estar firmada por Apple, macOS puede dejar de reconocer el permiso de Accesibilidad después de una actualización. Si «Abrir» lo vuelve a pedir, quita Entornos de la lista de Accesibilidad con el botón «−» y arrastra su ficha otra vez.

### Actualizaciones

La app busca una versión nueva al abrirse y una vez al día, te la enseña y, si aceptas, la descarga, comprueba su firma y se sustituye sola. También a mano, en **Entornos › Buscar actualizaciones…**. La búsqueda automática se desactiva en ese mismo menú.

## Límites

- macOS permite 16 escritorios por pantalla. Si la app no consigue crear uno, su ventana va al último y lo avisa.
- Cerrar un escritorio no cierra sus ventanas: macOS las pasa a otro de la misma pantalla.
- Los entornos grabados antes de la 0.4.0 no saben qué apps tenían abiertas: la app no cierra ninguna hasta que pulses «Grabar entorno», y lo avisa.
- Los entornos grabados antes de la 0.2.0 no guardaban el número de escritorios: se quedan con los que tenía su pestaña de pantallas.
- Una app que se cierra sin preguntar pierde lo que no guarde por su cuenta. Si una app sigue abierta al terminar, Entornos la trae delante y la enseña en su aviso, con su icono y un botón para ir a ella: suele estar preguntando si guardas.
- No guarda ventanas a pantalla completa ni ventanas privadas del navegador.
- Safari, Firefox y Arc se colocan, pero no se reabren sus pestañas.
- Los entornos grabados antes de la 0.3.0 no guardan la escena de OBS ni la conversación de Claude: pulsa «Grabar entorno» otra vez.
- La escena de OBS no se cambia mientras graba, emite o usa la cámara virtual. La colección de escenas y el perfil tampoco: los decide OBS.
- Con varias ventanas de Claude, se colocan todas, pero la app no elige la conversación de cada una.
- Si una app tarda mucho en abrir su ventana, puede quedar sin colocar: vuelve a pulsar «Abrir».
- Con varios perfiles en el navegador, la primera vez la app pasa un momento por los escritorios de sus ventanas para saber de qué perfil es cada una. Después lo recuerda.
- Sin el permiso de Automatización de un navegador o del Finder, sus ventanas no se tocan y la app lo avisa.

## Cómo coloca las ventanas

macOS no ofrece una forma oficial de mover ventanas entre escritorios. Comprobado en macOS 26.6 el 2026-12-26 y el 2026-12-27:

- Una app no puede enviar a otro escritorio las ventanas de otra: la llamada interna del sistema se ignora sin dar error.
- OBS acepta que otra app pulse una escena por Accesibilidad, pero no la cambia: la app hace un clic de verdad en su lista. Si OBS estaba cerrado, lo abre ya con la escena.
- Claude se abre en una conversación con sus propios enlaces `claude://`.
- Tampoco hay una llamada para crear o cerrar escritorios: la app abre Mission Control un momento y pulsa sus propios botones mediante Accesibilidad.
- El escritorio se cambia con la función rápida del sistema (⌃← y ⌃→), con el puntero en esa pantalla.
- Una app solo entrega una ventana mientras su escritorio está a la vista, pero una ventana ya tomada se puede mover desde donde esté, y cae en el escritorio a la vista de la pantalla a la que va. Por eso la app pasa una vez por cada escritorio para tomar sus ventanas y otra para recibir las que van a él.
- Una ventana viaja con su pantalla. Para cambiarla de escritorio dentro de una pantalla, la app la lleva a otra, cambia el escritorio y la trae de vuelta. Con una sola pantalla, la agarra por la barra de título mientras cambia el escritorio.
- Las apps solo dan acceso a las ventanas de los escritorios que se ven, y los títulos de las demás exigen el permiso de grabar la pantalla. La app no lo pide: empareja cada ventana del navegador con sus pestañas por su posición y, si dos coinciden, moviendo una unos puntos y devolviéndola.

## Compilar

Hace falta macOS 13 o posterior y las herramientas de línea de comandos de Xcode. No hay proyecto de Xcode. La primera vez, `scripts/sparkle.sh` descarga Sparkle y comprueba su huella.

```bash
scripts/build.sh
```

Compila `src/app/`, firma e instala en `/Applications/Entornos.app`. Con `--no-install` solo compila.

```bash
scripts/test.sh
```

Comprueba la detección de la pestaña, el reparto en otros monitores y el emparejado de ventanas. No toca ventanas ni datos.

Para publicar una versión: sube el número en `src/Info.plist` (los dos campos, iguales), añade su sección en `CHANGELOG.md` y ejecuta `scripts/release.sh`. Deja en `dist/` la imagen de disco universal, su huella y `appcast.xml`, que se adjuntan a la Release `v<versión>`. La firma de las actualizaciones usa una clave privada que solo está en el llavero del autor.

### Ayudas de terminal

El ejecutable de dentro de la app acepta estas opciones. Escriben y terminan:

- `--screens`: las pantallas conectadas y la pestaña que les corresponde.
- `--capture`: lo que hay abierto, como reparto.
- `--plan "Nombre"`: qué haría al abrir ese entorno, sin hacerlo.
- `--open "Nombre"`: lo abre. Con `--setup "Pestaña"`, en esas pantallas; también vale para `--plan`.
- `--arrange`: abre en los Ajustes del Sistema el panel para recolocar las pantallas.
- `--snapshot salida.png`: dibuja la ventana con datos inventados, sin tocar datos ni buscar actualizaciones. Con `--dark`, en modo oscuro.

Con la variable `ENTORNOS_DATA` usan otra carpeta de datos.

## Cómo está hecha

- `src/app/`: la app, en Swift y SwiftUI, compilada con `swiftc`.
  - `Screens.swift` y `WindowServer.swift`: pantallas, escritorios y ventanas.
  - `Desktops.swift`: crear y cerrar escritorios.
  - `Inside.swift`: la escena de OBS y la conversación de Claude.
  - `Model.swift`: lo que se guarda, la detección de la pestaña y el reparto en otros monitores.
  - `Contents.swift`: pestañas y perfiles del navegador, carpetas del Finder.
  - `Engine.swift`: leer lo abierto y colocar cada ventana.
  - `Access.swift`: el ayudante para dar el permiso de Accesibilidad.
  - `AppState.swift`, `MainView.swift`, `MapView.swift` y `main.swift`: la ventana y los menús.
- `src/icon.svg`: dibujo del icono; `src/AppIcon.icns` es el que lleva la app. `src/logo.svg` y `src/logo.png`: el mismo dibujo sin placa, para el lateral.
- `src/dmg-background.swift` y `src/dmg-guide.html`: fondo y guía de la imagen de disco.
- `scripts/`: compilar, probar y publicar.
- `tests/`: las comprobaciones de la lógica.

Los entornos se guardan en `~/Library/Application Support/Entornos/entornos.json`.

## Dependencias

- [Sparkle](https://sparkle-project.org) 2.11.0, licencia MIT, para las actualizaciones. La descarga `scripts/sparkle.sh` al compilar y su licencia va dentro de la app.

## Licencia

Software propietario: puedes descargar y usar la app; ver [LICENSE](LICENSE). No es un producto de Apple ni de Google ni está avalado por ellas.
