# AtomicCore

Capa de interfaz declarativa y host de vistas del proyecto.

## Arquitectura

1. **Motor reactivo:** [AtomicGraph](../AtomicGraph/README.md), motor portable escrito en C++20 con ABI C y adaptador Swift. La app lo integra como dependencia local.
2. **AtomicCore:** contiene el grafo de vistas, `GraphHost`, entorno, preferencias, layout y display list.
3. **AtomicUI:** contiene controles, escenas e integración con la plataforma.

AtomicGraph reemplaza a SwiftAttributeGraph como motor subyacente. La ruta concreta de la dependencia local depende de la disposición de los checkouts; consulta el `Package.swift` del proyecto para ver su configuración vigente.

El trabajo de compatibilidad con SwiftUI se basa en comportamiento observable y pruebas reproducibles. Los informes históricos de SwiftAttributeGraph pueden servir como antecedentes, pero sus resultados y rutas no describen automáticamente el motor actual. Las mediciones de AtomicGraph están documentadas en [AtomicGraph/README.md](../AtomicGraph/README.md).

Los paquetes y módulos actuales son `AtomicCore` y `AtomicUI`, respectivamente.

## Compilación y pruebas

Para compilar `AtomicCore` se requiere haber compilado previamente la librería estática de `AtomicGraph` (`../AtomicGraph/build-release/libatg.a`).

Para ejecutar los tests en macOS cuando el selector activo es Command Line Tools (que no incluye `XCTest`), usa la toolchain completa de Xcode:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test
```

Para compilar en modo release:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift build -c release
```

