# AtomicCore

Capa de núcleo declarativo y host de vistas del **Atomic SDK**.

## Arquitectura

1. **Motor reactivo ([AtomicGraph](https://github.com/erhusoft/AtomicGraph)):** motor portable escrito en C++11 con ABI C y adaptador Swift.
2. **AtomicCore:** grafo de vistas, `GraphHost`, entorno, preferencias, layout y primitivas base de ejecución.
3. **Stack superior:** `AtomicUI`, `AtomicRender`, `AtomicGraphics`, `AtomicText` y `AtomicKit` completan la capa de controles, renderizado, gráficos 2D, tipografía e integración con macOS y Windows.

La ruta concreta de la dependencia local hacia `AtomicGraph` depende de la disposición de tus checkouts; consulta `Package.swift` para ver la configuración vigente.

El trabajo de compatibilidad con SwiftUI se basa en comportamiento observable y pruebas reproducibles. Las mediciones y detalles del motor están documentados en [erhusoft/AtomicGraph](https://github.com/erhusoft/AtomicGraph).

## Compilación y pruebas

Para compilar `AtomicCore` en local se requiere haber compilado previamente la librería estática de `AtomicGraph` (`../AtomicGraph/build-release/libatg.a`).

Para ejecutar los tests en macOS cuando el selector activo es Command Line Tools (que no incluye `XCTest`), usa la toolchain completa de Xcode:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test
