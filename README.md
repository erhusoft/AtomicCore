# AtomicCore

Núcleo declarativo, layout y host de vistas del **Atomic SDK**.

## De qué se encarga
- **Grafo de vistas y estado:** `GraphHost`, propiedades de estado, entorno (`EnvironmentValues`), preferencias y ciclo de vida.
- **Layout y gestos:** contenedores, protocolos de layout, animaciones y reconocimiento de gestos.
- **Display list:** genera la lista de comandos visuales que consume `AtomicRender`.

## Dependencias
- [AtomicGraph](https://github.com/erhusoft/AtomicGraph)
- [AtomicGraphics](https://github.com/erhusoft/AtomicGraphics)
- [AtomicRender](https://github.com/erhusoft/AtomicRender)
