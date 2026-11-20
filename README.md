# SwiftUICore (nuestro equivalente)

Capa intermedia del proyecto, hecha desde cero. No reutiliza el proyecto SwiftGraph anterior.

Dependencias, de abajo hacia arriba:

1. Motor del grafo: `/Users/erhusoft/SwiftAttributeGraph`, rama `master` (paquete `SwiftAttributeGraph`), dependencia local por ruta (`.package(path: "../SwiftAttributeGraph")`).
2. Esta capa (`SAGCore`): grafo de vistas y host (`GraphHost`), entorno, preferencias, layout, display list.
3. `/Users/erhusoft/SwiftUI` (`SAGUI`): controles, escenas, integración con la plataforma. Lo que `SAGUI` necesita de `SAGCore` se expone con `@_spi(Host) public`.

Método: el mismo que con el motor. Se estudia el comportamiento del SwiftUICore de Apple (informes en
`/Users/erhusoft/NativeAttributeGraphBackendProbe/core/`, fases F1 a F8), se mide contra él y se reproduce con tests.

Estado: paquete `SAGCore` inicializado (Swift 6.2) con `DISENO-FRONTERA-CORE-UI.md` y esqueleto de `Sources/SAGCore` y `Tests/SAGCoreTests`.

Nombre provisional del módulo/paquete: `SAGCore` (se puede renombrar más adelante; la carpeta conserva el nombre SwiftUICore).
