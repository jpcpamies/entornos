# Registro de cambios

## 0.4.5 — 2026-12-27

- Menús más limpios: sin iconos y con todo el texto alineado a la izquierda. El menú Entornos dice qué versión tienes, y la búsqueda automática se activa y se desactiva ahí, sin marca.

## 0.4.4 — 2026-12-27

- La ventana sigue el modo claro u oscuro del Mac y cambia con él al momento. En claro se ve igual que antes.
- El dibujo del icono, sin su placa, a la izquierda de «Entornos» en el lateral.

## 0.4.3 — 2026-12-27

- Icono nuevo.

## 0.4.2 — 2026-12-27

- «Recolocar pantallas», sobre el mapa, abre los Ajustes del Sistema en el panel donde se arrastran las pantallas para cambiarlas de sitio.
- La versión y «Buscar actualizaciones» ya no salen en el lateral. Siguen en el menú Entornos.

## 0.4.1 — 2026-12-27

- La ventana tiene el mismo estilo que Skills y Proyectos: fondo blanco, lateral gris claro y botones redondeados. Es clara también con el Mac en modo oscuro.
- Ningún botón ni menú se queda marcado con un recuadro azul al abrir la ventana.
- Intro solo pulsa «Abrir» cuando la ventana lleva un momento delante: si estabas escribiendo en otra app, ya no abre el entorno sin querer.

## 0.4.0 — 2026-12-27

- Un entorno ya no cambia solo. El mapa enseña los escritorios que grabaste, no los que tienes abiertos, y «Abrir» vuelve siempre a ese número. Solo cambia al grabarlo o al editarlo en el mapa.
- «Abrir» cierra las apps que no son del entorno. Se lo pide como el Dock: la que tenga cambios sin guardar pregunta antes. Si sigue abierta al terminar, la app la trae delante y la enseña en su aviso con su icono, su nombre y un botón para ir a ella.
- Un entorno recuerda también las apps abiertas sin ventana, y las vuelve a abrir ocultas.
- Los entornos grabados antes de esta versión no cierran ninguna app hasta que pulses «Grabar entorno».

## 0.3.1 — 2026-12-27

- La ventana pasa detrás cuando haces clic en otra, como cualquier otra. Solo se queda encima mientras coloca las ventanas.
- Si un entorno se grabó con una versión anterior a la 0.2.0, la app avisa de que hay que grabarlo otra vez.
- Fuera los tres pasos de ayuda y su enlace «Cómo funciona».

## 0.3.0 — 2026-12-27

- OBS vuelve a la escena que tenía marcada al grabar el entorno. Si está grabando, emitiendo o con la cámara virtual en marcha, la app no la toca y lo avisa.
- Claude vuelve a la conversación que tenía abierta al grabar el entorno.
- Las ventanas ocultas que algunas apps tienen por dentro ya no se graban: Claude salía tres veces con una sola ventana abierta.
- El botón «Grabar así» se llama ahora «Grabar entorno».
- Los tres pasos de ayuda solo salen al pulsar «Cómo funciona».

## 0.2.0 — 2026-12-27

- «Abrir» deja en cada pantalla el número exacto de escritorios del entorno: crea los que faltan antes de colocar y cierra los que sobran al terminar. Antes, si faltaban, varias ventanas acababan en el mismo.
- Cerrar un escritorio no cierra ventanas: las que no son del entorno pasan a otro, y la app lo dice.
- «Grabar así» guarda también cuántos escritorios tiene cada pantalla. En los entornos grabados antes no se cierra ninguno hasta que los grabes otra vez o cambies algo en el mapa.
- En el mapa, al pasar el ratón por una pantalla, «−» y «+» le quitan o añaden un escritorio.
- Al proponer un reparto para otras pantallas, cada ventana que cambia de pantalla recibe su propio escritorio.

## 0.1.2 — 2026-12-26

- Colocar las ventanas es mucho más rápido: la app pasa una sola vez por cada escritorio y ya no espera entre un cambio y el siguiente. En la prueba, recolocar 10 ventanas en cuatro pantallas bajó de 28 s a 10 s.
- La ventana tiene botón de minimizar, y ⌘M.
- El Finder reabre cada ventana en su carpeta, también en discos externos. Antes podía abrir una ventana suelta sin la carpeta.

## 0.1.1 — 2026-12-26

- La ventana se abre centrada y entera en la pantalla del puntero. Antes, la primera vez, salía desplazada hacia abajo y a la derecha.
- La ventana explica cómo se usa en tres pasos. Se cierran con «Entendido» y vuelven con «Cómo funciona».
- «Abrir» pasa arriba, junto al nombre del entorno. «Así» se llama ahora «Grabar así».
- La pestaña de pantallas que eliges es la que se usa, aunque haya más conectadas: «Abrir» y «Grabar así» no tocan las que no son suyas. Antes se abría siempre en la detectada.
- Permiso de Accesibilidad: la app abre la lista en Ajustes del Sistema y pone debajo su ficha para arrastrarla. Vuelve sola cuando el permiso está dado.
- El mapa muestra el nombre de la app, la página o la carpeta cuando hay una sola en el escritorio.

## 0.1.0 — 2026-12-26

- Primera versión: app nativa para Mac con el aspecto de la familia.
- Entornos con nombre: deja tus apps como las quieres y pulsa «Así» para grabarlo. Se puede deshacer.
- «Abrir» abre las apps que faltan y lleva cada ventana a su pantalla, su escritorio y su posición. No cierra nada.
- Monitores en pestañas: cada combinación de pantallas tiene la suya y la conectada se detecta sola. Cada entorno guarda un reparto por pestaña.
- Con una combinación de pantallas nueva, la app propone un reparto con las mismas apps.
- Mapa para repartir a mano: arrastrar apps entre escritorios, añadirlas, quitarlas y ajustar su posición.
- Chrome, Brave y Edge reabren las pestañas de cada ventana en su perfil; el Finder, su carpeta.
- Imagen de disco para instalarla y actualizaciones desde la propia app, con Sparkle.
