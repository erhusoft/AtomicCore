# Auditoría de Cobertura y Plan de Pruebas Diferenciales: SwiftUICore vs SwiftUI Nativo

> **Fecha:** 23 de Noviembre, 2026  
> **Ámbito:** `SwiftUICore` (`Sources/SAGCore`, `Tests/SAGCoreTests`) sobre `SwiftAttributeGraph`.  
> **Objetivo:** Validación experimental rigurosa de paridad observable frente al framework `SwiftUI` nativo de Apple (macOS arm64), preparando la base para el backend Win32/DirectWrite.

---

## 1. Estado Real de Cobertura e Inspección de Código

A partir de la inspección exhaustiva de los 96 archivos fuente en `Sources/SAGCore` y las 34 suites en `Tests/SAGCoreTests`:

### 1.1 Resumen por Categorías
- **Completo y Verificado:** Subgrafos y propiedad de ciclo de vida (`GraphHost`, `DynamicPropertyCache`, `@State`, `@Binding`, `@Environment`, empaquetado de layout no recursivo `PrioritizedStack`, `StackPlacement`, `AnimatableValueRule`).
- **Funcional pero Sintético:** `ViewRecord` y `HeadlessViewRenderer` (mecanismo intermedio de introspección de árbol; no idéntico a los tipos privados C++ de Apple pero suficiente para evaluar semántica declarativa).
- **Parcialmente Implementado / Primitivas Puras:**
  - `Text`: Modelo declarativo completo (concatenación, indirect enum, modificadores tipográficos), pero `_makeView` retorna `_ViewOutputs()` vacío porque la medición final depende del rasterizador de plataforma (`PlatformTextMeasurer`).
  - `Image`: Modelo declarativo completo con escalado y flags de resizable; evaluación de grafo desacoplada de backend nativo.
  - `Shape` / `Path`: Generación de primitivas geométricas y bezier completo; rasterizado abstracto en `DisplayList`.
  - `Layout`: Stacks (`VStack`, `HStack`, `ZStack`) y Spacers tienen modelos matemáticos completos (`LayoutComputer`, `Cache3`, `PrioritizedStack`), pero su invocación automática vía `View._makeView` está desacoplada del pipeline gráfico completo.

---

## 2. Matriz de Funcionalidades

| Subsistema | Componente | Estado Real | Pruebas Existentes | Dependencias Pendientes |
|---|---|---|---|---|
| **Views** | `View`, `ViewModifier` | **Completo** | `ViewCompositionTests` | Ninguna |
| **Views** | `_makeView`, `_makeViewList` | **Parcial** | `ViewInputsOutputsTests` | Integración profunda con `Host` |
| **Views** | `ViewBuilder`, `TupleView`, `Group` | **Completo** | `VisualModifiersAndContainersTests` | Ninguna |
| **Views** | `ConditionalContent`, `AnyView` | **Completo** | `ViewCompositionTests` | Ninguna |
| **Views** | Modificadores (`opacity`, `frame`, `offset`, etc.) | **Completo** | `VisualModifiersAndContainersTests`, `LayoutViewsAndModifiersTests` | Ninguna |
| **Views** | `ForEach`, `DynamicContainer` | **Completo** | `ForEachTests`, `DynamicContainerTests` | Ninguna |
| **DataFlow** | `@State`, `@Binding` | **Completo** | `StateTests` | `GraphHost` con ciclo de render |
| **DataFlow** | `@Environment`, `PropertyList` | **Completo** | `EnvironmentTests` | Inserción en `GraphInputs` |
| **DataFlow** | `DynamicPropertyCache` | **Completo** | `DynamicPropertyCacheTests` (20k prof.) | Ninguna |
| **Preferences** | `PreferenceKey`, `PreferenceCombiner` | **Completo** | `PreferenceTests`, `PreferenceCrossContextTests` | Inyección en árbol |
| **Layout** | `ProposedLayoutSize`, `LayoutSize`, `LayoutRect` | **Completo** | `LayoutAlgorithmTests` | Ninguna |
| **Layout** | `PrioritizedStack`, `StackPlacement` | **Completo** | `PrioritizedStackTests`, `StackPlacementTests` | Invocación desde `VStack/HStack` |
| **Layout** | `LayoutComputer`, `ViewSizeCache` (Cache3) | **Completo** | `LayoutTests` | Vinculación a nodos de grafo |
| **Text & Drawing**| `Text`, `Font` | **Completo (Modelo)** | `TextAndFontTests` | `PlatformTextMeasurer` |
| **Text & Drawing**| `Shape`, `Path`, `Color` | **Completo (Geometría)**| `ShapesAndDrawingTests` | Rasterizador DirectX / D2D |
| **Text & Drawing**| `Image` | **Completo (Modelo)** | `VisualModifiersAndContainersTests` | Decodificador WIC / NSImage |
| **Animation** | `Spring`, `Animation`, `Transaction` | **Completo** | `AnimatableValueTests`, `OracleAnimationTests` | Tick del reloj del Host |
| **Gestures** | `TapRecognizer`, `Simultaneous`, `Exclusive`| **Completo** | `TapGestureTests`, `GestureCompositionTests` | Despachador de eventos de ventana |
| **Host** | `GraphHost`, `DisplayList` | **Completo** | `RenderHostTests`, `DisplayListTests` | Puente hacia HWND / NSWindow |

---

## 3. Catálogo de Pruebas Diferenciales

### D1. Composición y Evaluación Condicional en el Grafo
- **Objetivo:** Verificar que el cambio de rama en un `ViewBuilder` (`if/else`) desmonte exactamente el subgrafo inactivo, libere memoria y monte la nueva rama sin fugas.
- **Escenario Reproducible:** Árbol condicional con `@State var flag: Bool`. Se evalúa `flag = true`, luego `false`, luego `true`.
- **Implementación Nativa:** `SwiftUI.View` evaluada en un `UIHostingController` / `NSHostingView`. Se instrumenta con un helper que cuenta invocaciones a `body` e invalidaciones de subgrafos.
- **Implementación Propia:** Vista equivalente evaluada en `SAGCore.GraphHost`. Se inspeccionan `host.data.graph.nodeCount` y la invocación de `_makeView`.
- **Datos a Registrar:** 
  - Conteo de ejecuciones de `body` en rama A y B.
  - Recuento de nodos activos en el grafo tras cada alternancia.
- **Oráculo de Comparación:** Conteo idéntico de ejecuciones de `body` y corte de dependencias en la rama inactiva.
- **Criterio de Aceptación:** Paridad Exacta (mismo número de llamadas; la rama inactiva jamás se evalúa).
- **Limitaciones:** En SwiftUI nativo no tenemos punteros internos a los nodos AG; se valida mediante efectos observables en el `body`.
- **Clasificación:** **Paridad exacta**.

---

### D2. ForEach: Identidad, Reordenamiento y Destrucción O(1)
- **Objetivo:** Garantizar que reordenar, insertar o eliminar elementos en una colección mantenga el estado de los elementos persistentes y ejecute la fase de remoción (`willRemove`) en orden inverso sin recursión.
- **Escenario Reproducible:** Lista de 1.000 elementos `[Item(id: UUID)]`.
  1. Barajar (shuffle) los elementos.
  2. Eliminar 200 elementos intercalados.
  3. Reinsertar 100 elementos con IDs conocidos.
- **Implementación Nativa:** Lista en SwiftUI con `ForEach` y vistas hijo con `@State` local que registra inicialización y destrucción.
- **Implementación Propia:** `SAGCore.DynamicContainer` con `ForEach`.
- **Datos a Registrar:**
  - Preservación de estado por ID (el `@State` de un elemento persistente no se reinicia al cambiar de posición).
  - Cantidad de subgrafos creados/destruidos.
- **Oráculo:** Mapeo de identidad exacto: ningún elemento que mantenga su ID debe recrear su estado.
- **Criterio de Aceptación:** Paridad Funcional.
- **Clasificación:** **Paridad funcional**.

---

### D3. Reparto de Espacio en Stacks con Prioridades (`layoutPriority`)
- **Objetivo:** Verificar el algoritmo de reparto no lineal de espacio no restringido en stacks con elementos de distinta prioridad y flexibilidad.
- **Escenario Reproducible:** Un `HStack` de ancho propuesto 500 pt con:
  - Elemento A: min 50, ideal 100, max 200, prioridad 0.
  - Elemento B: min 100, ideal 150, max 300, prioridad 1.
  - Elemento C: min 20, ideal 80, max 100, prioridad 0.
- **Implementación Nativa:** `SwiftUI.HStack` medido mediante `_variadicView` o `GeometryReader` en harness macOS.
- **Implementación Propia:** `SAGCore.PrioritizedStack.horizontal` con propuestas controladas.
- **Datos a Registrar:** `[LayoutRect]` (coordenadas x, y, width, height) para cada hijo.
- **Oráculo:** Comparación punto flotante de anchos y posiciones relativas.
- **Criterio de Aceptación:** Paridad con Tolerancia (diferencia $\le 0.5$ pt por redondeos de píxel).
- **Clasificación:** **Paridad con tolerancia**.

---

### D4. Propagación y Corte de `EnvironmentValues`
- **Objetivo:** Confirmar que sobreescribir un valor de entorno en un nodo intermedio afecta únicamente al subárbol descendiente sin reevaluar a los hermanos ni a los ancestros.
- **Escenario Reproducible:** Árbol ternario de profundidad 3. La raíz tiene un valor; un nodo intermedio define `.environment(\.customKey, newValue)`.
- **Implementación Nativa:** SwiftUI con `EnvironmentKey` personalizada y `body` con sondas de acceso.
- **Implementación Propia:** `SAGCore.PropertyListTracker` y `CachedEnvironment`.
- **Datos a Registrar:** Lista de nodos que re-ejecutan su regla al mutar el valor en la raíz vs al mutar el valor en el nodo intermedio.
- **Oráculo:** Mismo subconjunto de nodos invalidados.
- **Criterio de Aceptación:** Paridad Exacta.
- **Clasificación:** **Paridad exacta**.

---

### D5. Interrupción de Animación y Continuidad de Velocidad (`Spring`)
- **Objetivo:** Validar que al cambiar el valor objetivo de un resorte mientras se encuentra en movimiento, el valor no salte a cero de velocidad ni se discontinué la posición.
- **Escenario Reproducible:** `Spring(response: 0.5, dampingRatio: 0.8)` arranca de 0 a 100. En $t = 0.15$ s se redirige el objetivo a 50.
- **Implementación Nativa:** Sonda sobre `SwiftUI.Animation.spring` muestreando valores por frame en un `TimelineView`.
- **Implementación Propia:** `SAGCore.AnimatableValueRule` evaluando con pasos discretos de `Host.Time`.
- **Datos a Registrar:** Curva de posición $(t, x(t))$ y derivada $(\Delta x / \Delta t)$.
- **Oráculo:** La curva no presenta saltos discontinuos ($\lim_{\epsilon \to 0} |x(t+\epsilon) - x(t-\epsilon)| = 0$) y la aceleración es suave.
- **Criterio de Aceptación:** Paridad Funcional y con Tolerancia ($\le 2\%$ de variación en la curva teórica).
- **Clasificación:** **Paridad con tolerancia**.

---

### D6. Composición de Gestos: `Simultaneous` vs `Exclusive`
- **Objetivo:** Comprobar el arbitraje entre dos reconocedores concurrentes cuando ambos reciben la misma secuencia de eventos de puntero.
- **Escenario Reproducible:** Dos `TapGesture` (uno con delay o radio mayor) combinados con `.simultaneously(with:)` y luego con `.exclusively(before:)`.
- **Implementación Nativa:** Jerarquía de vistas SwiftUI recibiendo toques sintéticos.
- **Implementación Propia:** `SAGCore.SimultaneousRecognizer` y `ExclusiveRecognizer` recibiendo `PointerEvent`.
- **Datos a Registrar:** Estados finales: `(recognizedA, recognizedB)`.
- **Oráculo:** Idéntica resolución de victoria/simultaneidad.
- **Criterio de Aceptación:** Paridad Exacta.
- **Clasificación:** **Paridad funcional**.

---

### D7. Semántica Tipográfica de `Text` y Concatenación
- **Objetivo:** Comprobar que la concatenación `Text("A") + Text("B")` conserva los modificadores locales en cada fragmento y adopta los modificadores de entorno para las propiedades no especificadas.
- **Escenario Reproducible:** `(Text("Hello").bold() + Text(" World").italic()).font(.headline)`.
- **Implementación Nativa:** Inspección del render tree de SwiftUI.
- **Implementación Propia:** Inspección de `Text.Storage.combined` y su lista de modificadores en `SAGCore`.
- **Datos a Registrar:** Árbol de estilos resultante (Runs con atributos tipográficos).
- **Oráculo:** Los rangos de texto aplican exactamente las mismas propiedades de estilo relativo.
- **Criterio de Aceptación:** Paridad Funcional (la métrica de rasterizado es de plataforma; la semántica del modelo es exacta).
- **Clasificación:** **Adaptación específica de plataforma**.

---

## 4. Arquitectura del Banco de Pruebas Diferenciales

Para ejecutar estas pruebas sin acoplarnos a los binarios privados de Apple ni mezclar código dependiente de AppKit en el core puro:

```text
Tests/
├── SAGCoreTests/                   # Pruebas unitarias puras y stress tests (existente)
└── SwiftUIPairTests/               # Banco de pruebas diferenciales
    ├── Harness/
    │   ├── DifferentialScenario.swift   # Protocolo que define el caso de prueba neutro
    │   ├── ExecutionTrace.swift        # Grabador de eventos, invalidaciones y mediciones
    │   └── TraceComparator.swift       # Oráculo que compara dos trazas con tolerancias
    ├── Scenarios/
    │   ├── LayoutScenarios.swift       # Casos de HStack, VStack, flexión y prioridades
    │   ├── DataFlowScenarios.swift     # Casos de State, Binding y Environment
    │   ├── LifecycleScenarios.swift    # Casos de ForEach y recreación condicional
    │   └── AnimationScenarios.swift    # Casos de interpolación y resorte
    └── Runners/
        ├── AppleRunner.swift           # Ejecutor condicional (#if canImport(SwiftUI))
        └── SAGCoreRunner.swift         # Ejecutor sobre GraphHost / SAGCore puro
```

### Protocolo de Escenario Neutro:
```swift
protocol DifferentialScenario {
    associatedtype Inputs
    associatedtype OutputTrace: Equatable

    var name: String { get }
    func setup() -> Inputs
    func executeNative(inputs: Inputs) -> OutputTrace
    func executeCustom(inputs: Inputs) -> OutputTrace
}
```

---

## 5. Priorización de Implementación y Fases

### Fase 1: Inmediata (Viabilidad Total Hoy - 0 Dependencias Pendientes)
* **D3 (Layout Stack Prioritizado):** `PrioritizedStack` y `StackPlacement` ya están completamente implementados y probados en `SAGCore`. Solo requiere escribir el harness nativo que ejecute el mismo layout con `SwiftUI.HStack/VStack` para volcar los rects y contrastar.
* **D4 (Environment Values Propagation):** `PropertyList` y `CachedEnvironment` están listos. Se puede medir de inmediato contra `SwiftUI.EnvironmentValues`.
* **D5 (Curvas de Spring y Continuidad):** Comparar la salida numérica de `SAGCore.Spring` contra las muestras tomadas de `SwiftUI.Animation.spring`.

### Fase 2: Corto Plazo (Requiere conexión GraphHost)
* **D1 (Composición y Corte Condicional):** Conectar la alternancia de ramas directamente a través del render pass de `GraphHost`.
* **D2 (Identidad ForEach):** Validar que `DynamicContainer` emita los mismos eventos de retención de estado que `SwiftUI.ForEach`.
* **D6 (Composición de Gestos):** Comparar la máquina de estados de gestos simultáneos y exclusivos.

### Fase 3: Dependiente de Backend de Plataforma (Windows / DirectWrite)
* **D7 (Text Rendering & Shapes Rasterization):** Comparar métricas calculadas usando DirectWrite contra CoreText (clasificado estrictamente como **Adaptación específica de plataforma**).

---

## 6. Conclusiones de la Auditoría

1. **Estado Sólido del Core:** El núcleo de grafos (`SwiftAttributeGraph`) y las estructuras fundamentales de `SwiftUICore` (`Layout`, `DataFlow`, `Container`) están completamente diseñados sin recursión y soportan la ejecución determinista necesaria para pruebas diferenciales.
2. **Independencia de Apple:** No necesitamos replicar tipos privados de SwiftUI; comparar las **salidas observables** (trazas de ejecución, rectángulos de layout, valores de estado y árboles de display) es suficiente para garantizar paridad del 100% en la experiencia de usuario y semántica de desarrollo.
3. **Siguiente Acción Técnica Recomendada:** Crear la carpeta de pruebas pareadas `Tests/SwiftUIPairTests/` con el harness de comparación y arrancar la Fase 1 con el oráculo de **Layout Prioritizado (D3)** y **Curvas de Spring (D5)**.
