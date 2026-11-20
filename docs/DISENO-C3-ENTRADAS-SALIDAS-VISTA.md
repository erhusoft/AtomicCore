# Diseño C3: entradas y salidas de vista en SAGCore

Estado: propuesta de diseño, sin código. [O] = leído en los informes o en el código; [?] = inferido.
Fuentes: F2 = `SWIFTUICORE_FASE2_CICLO_GRAPHHOST.md` (§3-4), F3 = `..._FASE3_ATRIBUTOS_DE_VISTA.md`,
F4 = `..._FASE4_SUBGRAFOS.md`, FR = `DISENO-FRONTERA-CORE-UI.md`, GH = `Sources/SAGCore/GraphHost.swift`.
Numeración [O]: resuelta por el dueño en `ESTADO.md` §4 (commit 8e65e53); C3 = entradas y salidas de vista, C4 = subgrafos dinámicos y contenedores. Ver decisión 5.

## 1. Qué son entrada y salida de vista en Apple

| Tipo de Apple | Qué se sabe | Fuente |
|---|---|---|
| `_GraphInputs` | Existe y es grande: 439 símbolos base. Tiene `intern` genérico que solo hace `GetCurrent + GetGraph` y delega en `GraphHost.intern`, que crea constantes en el **subgrafo global** del host | [O] FR §2 (G2); F4 §1 (`AGSubgraphGetGraph`), §3 |
| `_ViewInputs` | 377 símbolos base. Los offsets de `CreateOffsetAttribute2` (0,0x10)/(0x10,0x20)/(0x20,0x20) en `_makeView`/`_makeInputs` sugieren campos de geometría de 16 y 32 B | [O] recuentos FR §2, F3 §5; [?] qué campos son |
| `_ViewOutputs` | 41 símbolos base: tipo pequeño | [O] FR §2; [?] campos |
| `_GraphValue<V>` | Punto de construcción de `_makeView` | [O] FR §3; [?] representación |

Qué lleva cada uno [?]: los informes NO enumeran los campos de `_GraphInputs`/`_ViewInputs`/`_ViewOutputs`.
Lo que sí está medido y permite inferirlos:
- Los 7 atributos raíz de `GraphHost.Data` (`time`, `environment`, `transaction`, `updateSeed`, `transactionSeed`,
  `isHiddenForReuse`, `hostPreferenceKeys`) viven en el subgrafo global [O F2 §4, GH l.43-62]; que `_GraphInputs`
  copie los tres primeros como atributos es [?] (encaja con F3 §1.1: `External<Time>` 12 sitios, `Map<EnvironmentValues>` 14).
- Las salidas raíz que el host lee son `_rootDisplayList`, `_rootLayoutComputer` y 3 `WeakAttribute`, creadas en
  `instantiateOutputs` dentro del subgrafo hijo [O F2 §4, l.113; ? que sea el hijo].
- Quién crea: toda vista crea sus atributos con `Attribute.init(body:value:flags:update:)` (704 sitios, 633 sin valor
  inicial) desde `_makeView`/`_makeInputs`; `AGGraphCreateAttribute` no se llama [O F3 §1.1-1.2]. La vista raíz es un
  `External<V>` (`External<EmptyView>`, 9 sitios en el rango de `ViewGraph`, `0x1e7a34aa4`) [O el recuento; ? el papel].
- Quién lee: las reglas hijas leen entradas con `AGGraphGetValue` opciones 0 (1990/2003) [O F3 §2.1]; el host lee
  las salidas raíz con `AGGraphGetWeakValue` al final de `render` (`0x1e7a32d70`) [O F2 §3.1].
- Flags: `AGGraphSetFlags(#1)` en 37 sitios (`_ShapeView._makeView`, `ForEach._makeViewList`...) [O F3 §3] y el host
  actualiza con `AGSubgraphUpdate` + `AGSubgraphIsDirty` sobre esa máscara [O F2 §3.2; GH `updateOutputsFlag` l.139].

**Par mínimo para SAGCore sin UI** [?]: entrada = {host/grafo, `time`, `environment`, `transaction`} + el atributo
del valor de la vista; salida = un atributo de salida con flag `0x1`, que el host guarda como `WeakAttribute`.
Nada de geometría, preferencias ni display list (§5).

## 2. Tipos propuestos (un tipo por archivo, `Sources/SAGCore/`)

| Tipo | Responsabilidad | Firma pública |
|---|---|---|
| `GraphInputs` | Copia barata (solo IDs) de las entradas comunes; ref. no retenida al host para `intern` | `@_spi(Host) public struct GraphInputs { public let time: Attribute<Time>; public let environment: Attribute<EnvironmentValues>; public let transaction: Attribute<Transaction>; init(host: GraphHost) }` |
| `ViewInputs` | Entradas de una vista: `base: GraphInputs` + dueño | `public struct ViewInputs { @_spi(Host) public var base: GraphInputs; @_spi(Host) public let owner: Subgraph }` |
| `GraphValue<V>` | Atributo del valor de la vista (`_GraphValue`) | `public struct GraphValue<V> { @_spi(Host) public let value: Attribute<V> }` |
| `ViewOutputs` | Salidas por clave; C3 solo define el almacén, C7/C8 añaden claves | `public struct ViewOutputs { @_spi(Host) public subscript<K: ViewOutputKey>(key: K.Type) -> Attribute<K.Value>? { get set } }` |
| `ViewOutputKey` | Clave de salida tipada | `@_spi(Host) public protocol ViewOutputKey { associatedtype Value }` |
| `ViewOutputBuilder` (en `GraphHost`) | Crea entrada+salida raíz dentro de `rootSubgraph` | `@_spi(Host) public func makeRootView<V>(_ view: V, _ make: (GraphValue<V>, ViewInputs) -> ViewOutputs) -> ViewOutputs` |

`_makeView` no se fija aquí: C3 usa el cierre `make` como sustituto, para no adelantar el protocolo `View` (C2) [?].

Creación dentro del dueño (patrón F4 §3, 70/78 funciones; ya implementado en `GraphHost.inScope`, GH l.495-509):
```
onInstantiateOutputs = { host in                     // llamado por instantiateIfNeeded() (GH l.355)
  GraphHost.inScope(of: host.data.rootSubgraph, in: graph) {   // ClearUpdate; GetCurrent; SetCurrent(root)
    let input  = graph.makeInput(view, comparison: .equatableUnlessPOD)   // External<V>
    let inputs = ViewInputs(base: GraphInputs(host: host), owner: rootSubgraph)
    var outs   = make(GraphValue(value: input), inputs)   // las reglas se crean aquí, en rootSubgraph
    for a in outs.all { graph.setFlags(GraphHost.updateOutputsFlag, for: a) }  // SetFlags(#1)
    host.rootOutputs = outs.mapToWeak()                    // AGCreateWeakAttribute
  }                                                         // SetCurrent(previo); SetUpdate(token)
}
```
`GraphInputs.intern(_:)` [?] (constantes): `inScope(of: data.globalSubgraph)` + `makeInput`, cacheado por clave en el host
(F4 §3 `GraphHost.intern`; riesgo de acumulación F4 §7.4). No entra en el paso 1 de C3; se deja anotado.

## 3. API del motor por parte (solo públicas, grep en `Sources/SwiftAttributeGraph`)

| Parte | Equivalente AG | Función pública exacta |
|---|---|---|
| Dueño | Get/SetCurrent, ClearUpdate/SetUpdate | `Subgraph.current` (get/set, `Subgraph+Current.swift:18`); `Graph.clearUpdate() -> UnsafeRawPointer?`; `Graph.setUpdate(_:)` |
| Entrada vista raíz | `External<V>` | `Graph.makeInput<Value>(_ value: Value, comparison: Comparison = .viewValue) -> Attribute<Value>` |
| Cambio del valor | `AGGraphSetValue` | `Graph.setValue<Value>(_ value: Value, for attribute: Attribute<Value>)` |
| Regla de salida | `Attribute.init` con `Rule` | `Graph.makeRule<R: Rule>(_ rule: R, comparison: Comparison = .viewValue) -> Attribute<R.Value>` |
| Salida con estado | `StatefulRule` | `Graph.makeStatefulRule<Value>(initialValue:comparison:_:)` (C3 no lo necesita) |
| Lectura en regla | GetValue op. 0 | `Graph.value(of:)` / `Attribute.wrappedValue` |
| Flag de salida | `AGGraphSetFlags(#1)` | `Graph.setFlags<Value>(_ flags: AttributeFlags, for: Attribute<Value>)` |
| Salida débil | `AGCreateWeakAttribute` | `WeakAttribute.init(_ attribute: Attribute<Value>)` |
| Lectura del host | `AGGraphGetWeakValue` | `Graph.value<Value>(of weakAttribute: WeakAttribute<Value>) -> Value?` (ya en `readWeakRootOutput`, GH l.387) |
| Recálculo | `AGSubgraphUpdate` / `IsDirty` | `Graph.update(_ subgraph: Subgraph, flags: AttributeFlags = .all)`; `Graph.isDirty(_:flags:)` |
| Recuento | `AGGraphGetCounter` | `Graph.counter(for:)`, `Graph.nodeCount` |

Lo que el motor NO tiene y va a `NECESITA-DEL-MOTOR.md` (sin emular):
- `AGAttributeTypeFlags` en la creación (`#0x10`, 73 sitios, F3 §1.1, §7): no hay parámetro de flags de tipo en
  `makeRule`/`makeInput`. C3 no lo necesita; se registra para C8/C9.
- `AGGraphGetValueState` (ya registrado, NECESITA §2): impediría afirmar en depuración que la lectura raíz no evalúa;
  C3 lo comprueba con contador de evaluaciones en el test (§4).

## 4. Conexión con el host y cuándo se recalcula

1. `render(at:readOutputs:)` (GH l.403) → `updateOutputs(at:)` → `instantiateIfNeeded()` crea entrada/salida una sola vez
   (§2) → `graph.update(data.globalSubgraph, flags:)` evalúa las salidas con flag `0x1` (y sus dependencias) [O F2 §3.2].
2. Después, `readOutputs` llama a `readWeakRootOutput(host.rootOutputs[K.self])` [O F2 §3.1 l.86]. Contrato: **la regla
   ya está limpia**, así que `Graph.value(of: WeakAttribute)` solo devuelve el valor. Se verifica con un contador de
   evaluaciones de la regla de prueba que no sube durante la lectura.
3. Cambiar la vista: `runTransaction { graph.setValue(nuevaVista, for: input) }` (GH l.434), que ya hace
   `graph.update(globalSubgraph)` [O F2 §3.3]. Fuera de transacción no se escribe la entrada.
4. Cambio propuesto en GH: `updateOutputs(at:)` y `runTransaction` pasan `flags: GraphHost.updateOutputsFlag` en vez de
   `.all` [?]. El doc del motor dice que `update(_:flags:)` visita «attributes with `flags`»: si una salida sin flag no
   se actualiza con `.all`, la lectura evaluaría dentro de `readOutputs`. El paso 3 de §6 lo fija con un test.
5. `uninstantiate` invalida `rootSubgraph` (GH l.240): entrada y salida mueren con él; `rootOutputs` se vacía y el host
   conserva el valor de la vista para recrearlas en el siguiente `instantiateIfNeeded` [?, decisión 2].

## 5. Límites

Fuera de C3: layout (`LayoutComputer`, offsets 0x10/0x20, `GetInputValue` lector explícito; C7, F3 §2.1, §5), entorno
real (`PropertyList`/`Tracker`, `Map<EnvironmentValues>`; C5), preferencias (`External<PreferenceKeys>`, combinadores
débiles; C6), display list (`_rootDisplayList`, `CreateWeakAttribute` x6 por regla; C8), animación (`GetFlags/SetFlags`
en pares, C9), subgrafos dinámicos (`Create2`, `AddChild2`), geometría y los 12 atributos + 2 offsets de
`ViewGraph.init` (F2 §4 l.112). Motivo: cada uno tiene su informe y sus huecos de motor; C3 solo fija el contrato
entrada→regla→salida→host, que todos reutilizan.
SAGUI: solo ve `ViewInputs`, `ViewOutputs`, `GraphValue` como tipos públicos opacos; usa `makeRootView` y
`readWeakRootOutput` vía `@_spi(Host)` desde su host de plataforma. No puede: crear atributos fuera de `inScope`,
tocar `Subgraph.current`, poner flags, escribir entradas fuera de `runTransaction`, ni guardar `Attribute` fuertes de
salida (solo `WeakAttribute` vía host) [?].

## 6. Orden de implementación (TDD, un commit por paso)

1. **`GraphInputs` + `ViewInputs` + `GraphValue`.** Test rojo: tras `instantiateIfNeeded()` con un `make` vacío,
   `inputs.base.time == host.data.time` (mismos IDs, no nodos nuevos), `inputs.owner == data.rootSubgraph`,
   `nodeCount == base + 1` (solo el `External<V>`), y `Subgraph.current` restaurado al valor previo.
2. **`ViewOutputs` + `ViewOutputKey` + `makeRootView`.** Test rojo: `make` crea una regla `BodyCount` (lee
   `input` y cuenta evaluaciones); tras `instantiateIfNeeded`, la salida está en `rootSubgraph`
   (`graph.isValid` + `uninstantiate` la libera: `nodeCount` vuelve a base + 7), tiene `flags(of:) == 0x1`, y
   `rootOutputs[K.self]` es un `WeakAttribute` cuya `.attribute` es esa regla. Prueba de profundidad: N/A (sin recorrido).
3. **Recálculo en `render` sin evaluar en la lectura.** Test rojo: `render(at:)` evalúa la regla 1 vez antes de
   `readOutputs`; dentro de `readOutputs` el contador no sube; `runTransaction { setValue }` + `render` → 2 evaluaciones
   y valor nuevo; valor igual → sigue en 2 (corte por igualdad). Si falla con `.all`, aplicar §4.4.

## 7. Riesgos y decisiones abiertas

1. **Dónde vive el `External<V>` de la vista raíz** (global o `rootSubgraph`). Apple crea los atributos de
   `ViewGraph.init` en el global [O F2 §4] pero no dice dónde está el de la vista [?]. Recomiendo `rootSubgraph`
   + valor guardado en el host: `uninstantiate` deja el grafo exactamente en base + 7, comprobable.
2. **`.all` frente a `0x1` en `update`.** Recomiendo `updateOutputsFlag` en `updateOutputs`/`runTransaction` y test
   del paso 3; si el motor actualiza también atributos sin flag con `.all`, documentar y no tocar GH.
3. **Salidas por clave vs. campos fijos.** Apple tiene `_ViewOutputs` pequeño con campos [O tamaño, ? campos].
   Recomiendo almacén por clave en C3 (no adivina campos) y migrar a campos fijos en C7/C8 si se mide coste.
4. **`intern` de constantes en el global** (F4 §3, §7.4: crecen hasta destruir el host). Recomiendo posponerlo y,
   cuando llegue, con caché acotada por tipo y test de `nodeCount` tras crear/destruir muchas vistas.
5. **Numeración C2/C3** (resuelta): el dueño renumeró en `ESTADO.md` §4 (commit 8e65e53); C3 = entradas/salidas y C4 = subgrafos dinámicos.

## [?] pendientes
- Campos reales de `_GraphInputs`, `_ViewInputs`, `_ViewOutputs` y representación de `_GraphValue` (no en F2-F4).
- Si `External<EmptyView>` (9 sitios) es la vista raíz y en qué subgrafo se crea.
- Si `update(_:flags: .all)` actualiza atributos con flags `0`.
