<p align="center"><img src="docs/icon.png" width="160" alt="Icono de Entornos"></p>

# Entornos

App para Mac que abre de un clic un conjunto de apps con cada ventana en su pantalla y su escritorio.

**Estado: en construcción.** De momento la app detecta las pantallas conectadas y los escritorios de cada una.

<p align="center"><img src="docs/modal.png" width="460" alt="Ventana de Entornos con dos pantallas de ejemplo"></p>

<p align="center"><sub>La captura usa pantallas inventadas.</sub></p>

## Plan

- [x] 1. Base: la app en el Dock, con el modal y las pantallas detectadas.
- [ ] 2. Guardar lo abierto como entorno con nombre.
- [ ] 3. Abrir un entorno con las mismas pantallas.
- [ ] 4. Abrirlo con menos pantallas y guardar esa otra distribución.
- [ ] 5. Actualizar, renombrar y borrar entornos.

## Cómo coloca las ventanas

Comprobado en macOS 26.6.2 el 2026-12-26, con Chrome:

- macOS no deja que una app mueva a otro escritorio las ventanas de otra: la llamada privada se ignora sin dar error.
- Sí funciona saltar al escritorio (⌃← y ⌃→ con el puntero en esa pantalla) y abrir allí la ventana.
- Una ventana ya abierta se lleva agarrándola por la barra de título mientras se salta. El arrastre tiene que ser gradual, y hay que comprobar que la ventana se ha movido antes de saltar.
- Una ventana recién cerrada en un escritorio que no se ve puede seguir saliendo en la lista del sistema hasta que se visita ese escritorio.

## Requisitos

- macOS 13 o posterior. Probada solo en macOS 26.6.2.
- Para compilarla, las herramientas de línea de comandos de Xcode.

## Compilar

```bash
scripts/build.sh
```

Compila, firma con el certificado local e instala en `/Applications`. Con `--no-install` solo compila.

- `Entornos --screens` escribe las pantallas conectadas.
- `Entornos --snapshot salida.png` dibuja la ventana con pantallas inventadas.

## Datos

Los entornos se guardarán en `~/Library/Application Support/Entornos/`, nunca en este repositorio.
