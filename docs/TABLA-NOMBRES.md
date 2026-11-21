# Tabla de nombres: AttributeGraph de Apple → motor (SAG) → SAGCore → verificación

Para el núcleo (SAGCore) y la UI (SAGUI). Sirve para saber a qué llamada de Apple corresponde cada función nuestra, sin depender de la memoria. Los nombres de Apple son los de `AttributeGraph` en la cabecera nativa; los nuestros son los de `Sources/SwiftAttributeGraph` (verificados contra el código). La columna de verificación es el escenario del oráculo (`NativeProbe/run.py`, 141 escenarios iguales a Apple).

Regla: se compara **comportamiento**, no nombres. Un nombre distinto nunca basta para dar algo por equivalente.

## Grafo (motor)

| Apple (AG) | SAG (motor) | Uso en SAGCore / SAGUI | Verificación |
|---|---|---|---|
| `AGGraphGetValue` | `Graph.value(of:)` | lectura de atributos | `direct-edge-*`, `dynamic`, `cut` |
| `AGGraphSetValue` | `Graph.setValue(_:for:)` | escritura de entradas | `direct-edge-*` |
| `AGGraphGetInputValue` | `Graph.inputValue(of:for:)` | lector explícito (`LayoutProxy`) | `get-input-value-explicit-reader` |
| `AGGraphSetOutputValue` / `GetOutputValue` | `RuleContext.value` / `context.hasValue` (regla con estado) | `StatefulRule` (`DisplayListItemRule`, `AnimatableValueRule`) | `stateful-no-write-cut`, `stateful-has-value-and-revert` |
| `AGGraphClearUpdate` / `AGGraphSetUpdate` | `Graph.clearUpdate()` / `Graph.setUpdate(_:)` | `GraphHost.withUpdate`, render | `clear-set-update`, `clear-set-update-nested-reverse` |
| `AGCreateWeakAttribute` | `WeakAttribute(_:)` | `PreferenceCombiner`, `GeometryProxy` | `weak-attribute-in-rule`, `weak-attribute-outside-rule` |
| `AGCreateWeakAttribute` / `AGWeakAttribute` (`AnyWeakAttribute`) | `AnyWeakAttribute(_:)` (sin tipo) y `WeakAttribute(_:)` (tipado) | referencias débiles sin tipo | `any-weak` |
| `AGWeakAttributeGetAttribute` | `WeakAttribute.attribute` | resolución de débiles | `weak-*` |
| `AGGraphGetWeakValue` | `WeakAttribute.value` / `changedValue(options:)` | lectura de débiles | `weak-*` |
| `AGGraphCreateOffsetAttribute` / `AGGraphCreateOffsetAttribute2` (`create(self:offset:)` / `create(self:offset:size:)`) | `Attribute.create(offset:)` / `Attribute.create(offset:size:)` (vía `Graph.makeOffsetIndirect(of:offset:)` / `makeOffsetIndirect(of:offset:size:)`); y para keyPath `Graph.makeOffsetFieldAttribute(keyPath:)` | desplazamientos de atributos bitwise | `offset-*`, `AppleNamesOffsetTests` |
| `AGGraphSetFlags` / `GetFlags` | `Graph.setFlags(_:for:)` / `Graph.flags(of:)` (y `Attribute.flags`) | filtros de subgrafo | `set-flags-bit3-and-mask`, `set-flags-high-bits` |
| `AGGraphGetCurrentAttribute` | `Graph.currentAttribute` (estático) | identidad de la regla en curso | `get-current-attribute` |
| `AGGraphCurrentAttributeWasModified` | `Graph.currentWasModified` (estático) | detección de escritura en regla | `current-attribute-was-modified`, `…-invalidate` |
| `AGGraphMutateAttribute` | `Graph.mutateBody(of:as:invalidating:)` | cambio de cuerpo (`PreferenceBridge`) | `mutate-body-and-invalidate-value` |
| `AGGraphInvalidateValue` | `Graph.invalidateValue(of:)` | invalidación de valor | `invalidate-in-rule` |
| `AGGraphInvalidateAllValues` | `Graph.invalidateAllValues()` | invalidación de todas las reglas (el valor se conserva) | `invalidate-all-values` |
| `AGGraphGetValueState` (`AGValueState` / `AGAttribute.valueState`) | `Graph.valueState(of:)` → `ValueState` (sucio, pendiente, valor, autoModificado; sin bits de hilo principal) [Nota: en Apple es propiedad del atributo, ver discrepancias abajo] | diagnóstico de estado | `value-state` |
| `AGGraphGetAttributeSubgraph` (`AGAttribute.subgraph`) | `Graph.subgraph(of:)` [Nota: en Apple es propiedad del atributo] | subgrafo dueño de un atributo | `attribute-subgraph` |
| `AGGraphAnyInputsChanged` | `Graph.anyInputsChanged(excluding:)` | corte por exclusiones (`DisplayListItemRule`) | `any-inputs-changed*` |
| `AGGraphCompareValues` / `AGCompareValues` | `Comparison` (`.equatableUnlessPOD`, `.equatableAlways`, …) | política de igualdad | `compare-values-*` |
| `AGGraphGetCounter` | `Graph.counter(for:)` | contadores de nodos y subgrafos | `get-counter`, `get-counter-context` |
| `AGGraphMakeMap` (`map`) | `Graph.makeMap(_:comparison:_:)` / `map` | proyección de atributo (`CachedEnvironment`) | `map-cut-and-change`, `map-and-property-wrappers` |
| `AGGraphSetNeedsUpdate` | `Graph.setNeedsUpdate()` / `GraphHost.setNeedsUpdate` | invalidación de propiedades | `shared-context-needs-update` |
| `AGGraphSetInvalidationCallback` | `GraphContext.setInvalidationCallback(_:)` | puente entre contextos | `shared-context-invalidation-callback` |
| `AGGraphRegisterDependency` | `Graph.registerDependency(on:)` (dependencia sin lectura desde la regla en curso; SwiftUI la llama en 4 sitios con opción 0) | dependencia explícita en reglas | `register-dependency-in-rule` |
| `AGComparisonMode` (`ComparisonMode`, 4 modos) | `ComparisonMode` tiene 2 (`equatableUnlessPOD`, `equatableAlways`); `ValuePolicy.comparison(_:)` los envuelve | comparación de valores | `compare-values-*` |
| `AGComparisonMode` bitwise (0) e indirect (1) | sin modelar: en todas las entradas medidas dan lo mismo que bitwise, así que no se distinguen todavía | pendiente | `compare-mode` (medido en Apple, sin sonda propia aún) |
| `compareValues(_:_:mode:)` público | sin equivalente público todavía. Medido en Apple, ya con calentamiento (dos llamadas previas, 2026-11-20): modos 0 y 1: todo `false` (bytes). Modo 2: `==` en `String` sintetizado, `String` con `==` parcial y clase `Equatable`; el POD con `==` parcial da `false` (bytes). Modo 3: `==` en POD con `==` parcial y `String` sintetizado; `String` con `==` parcial da `false`; la clase `Equatable` da `true`. No hay una regla única entre `==` y bytes: depende de la forma del tipo. La ruta C `0x103` (atributos) sí coincide con el motor. Implementado en el motor (`compareValues(_:_:mode:)` y `compareValues(_:_:options:)`), en su forma caliente; diferencia conocida: `equatableAlways` con un struct que tiene `String` y `==` parcial da `false` en Apple y `true` aquí. Pendiente: implementar la pública solo con más medidas. |
| `AGAttribute._indirectDependency` (`AGGraphGetIndirectDependency` / `AGGraphSetIndirectDependency`) | `Graph.dependency(of:)` / `Graph.setDependency(_:for:)` | dependencia indirecta (SwiftUI en 22 sitios) | `indirect-dependency-cut-and-redirect` |
| `AGGraphBeginDeferringSubgraphInvalidation` / `AGGraphEndDeferringSubgraphInvalidation` | `Graph.beginDeferringSubgraphInvalidation()` / `Graph.endDeferringSubgraphInvalidation(wasDeferring:)` (`withoutSubgraphInvalidation` usa el par) | aplazar liberación y observadores | `deferring` |
| `AGSubgraphAddChild2` / `GetChild` / `GetChildCount` / `GetParent` / `GetParentCount` | `Subgraph.addChild(_:tag:)`, `child(at:)`, `childCount`, `parent(at:)`, `parentCount` (etiqueta de 2 bits; medido nativo, no en el oráculo comparativo) | hijos y padres de subgrafo | `SubgraphAccessorsTests` (medido con `subgraph-accessors` y `subgraph-tags` en Apple) |
| `AGSubgraphAddObserver` / `AGSubgraphRemoveObserver` (`ObserverID`) | `Subgraph.addObserver(_:) -> ObserverID` / `Subgraph.removeObserver(_:)` | observadores de invalidación de subgrafo | `subgraph-observers` |
| `AGComparisonOptions` (`ComparisonOptions`) | `ComparisonOptions` con los bits de Apple (`copyOnWrite` 1<<8, `fetchLayoutsSynchronously` 1<<9, `traceCompareFailed` 1<<31) y `mode` (byte bajo). Medido: el bit 9 cambia el modo 3 con `String` (`0x303` por `==`; `0x103` por bytes hasta que el layout está listo) y no cambia el modo 2. Implementado en el motor (`compareValues(_:_:mode:)` y `compareValues(_:_:options:)`), en su forma caliente; diferencia conocida: `equatableAlways` con un struct que tiene `String` y `==` parcial da `false` en Apple y `true` aquí. Pendiente: `compareValues(_:_:options:)` público, porque sin el bit 9 Apple compara la primera vez por bytes y no lo reproducimos. | `ComparisonOptionsTests`, `compare-options` (medido) |
| `AGGraphGetAttributeGraph` (`AGAttribute.graph`) | `GraphRegistry.graph(forTag:)` interno (en SAG el handle `Attribute` no expone `graph` público directamente; Apple lo expone como `AGAttribute.graph`) | resolución del grafo dueño | `get-attribute-graph` |
| `AGGraphGetIndirectAttribute` / `SetIndirectAttribute` (`AGAttribute.source`) | `Graph.source(of:)` / `setSource(_:for:)` (en Apple `source` es propiedad mutable en el atributo/indirecto) | redirección de indirectos | `indirect-*` |
| `AGGraphGetAttributeSubgraph2` (`subgraphOrNil`) | `Graph.subgraphOrNil(of:)` (nil si el subgrafo se liberó) [En Apple: propiedad `AGAttribute.subgraphOrNil`] | subgrafo opcional de un atributo | `subgraph-or-nil` |
| `AGGraphCreateIndirectAttribute` (`createIndirect(self:)`) | `Attribute.createIndirect()` (= `Graph.makeIndirect`); la variante con tamaño (`createIndirect(self:size:)`) sin implementar: medido en Apple, con una entrada aborta sin mensaje tanto con tamaño 0 como con 8 (la causa no depende del tamaño; y la fuente de desplazamiento (`AGGraphCreateOffsetAttribute2` sobre un campo de un struct de dos Int64) también aborta, antes de crear el indirecto; la causa del aborto de desplazamiento tampoco está resuelta). Prueba final: `AGGraphCreateIndirectAttribute2` aborta con los tamaños 0, 4, 8 y 16, tanto sobre una entrada como sobre un campo de desplazamiento (creado con `pair[dynamicMember:]`, que sí se crea); ningún tamaño probado es aceptado. | atributo indirecto | `indirect-*` (vía `IndirectHandle`), `CreateIndirectTests` |
| `AGSubgraphGetCurrentGraphContext` (`currentGraphContext`) | sin implementar: no hay caso medido en que devuelva un valor | contexto del subgrafo actual | medido en Apple: `nil` fuera de un subgrafo, dentro de una regla del padre, dentro de una regla del hijo y durante `update(flags:)` de subgrafo. El aborto anterior era un error de la sonda (un subgrafo de otro grafo). Pendiente: probarlo con un grafo compartido (`Graph(shared:)`), que es el único contexto distinto que falta medir. | `currentGraphContext` (sonda, pendiente) |
| `AGGraphPrefetchValue` (`prefetchValue`) | `Attribute.prefetchValue()` (ejecuta la regla sucia ahora; la lectura siguiente no la repite) | precarga de valor | `prefetch`, `PrefetchValueTests` |
| `AGGraphVerifyType` / `verify` | sin implementar todavía | verificación de tipo | pendiente de medir |
| `AGGraphInit(shared:)` (`Graph(shared:)`) | sin implementar todavía | grafo compartido | pendiente de medir |
| `AGGraphCreateShared` (`Graph(shared:)`) | sin implementar: decisión de diseño pendiente (una referencia nueva que comparte estado, no la misma identidad) | grafo compartido | medido en Apple (sonda nativa, 2026-11-20): una regla de un grafo compartido lee una entrada del primer grafo (valor 7); la referencia devuelta no es la misma (`sameGraphPointer=false`); el contexto actual dentro de la regla sigue siendo nil. Implementarlo exige que dos `Graph` compartan el estado de tablas, lo que cambia el modelo de un grafo por hilo. | pendiente |
| `RuleContext.update(body:)` | implementado: el cuerpo corre como parte del atributo del contexto (atributo actual y dependencias) | actualización dentro de una regla | medido en Apple (sonda, 2026-11-20): una lectura dentro del cuerpo crea dependencia igual que fuera (2 y 2); la bandera de automodificación es igual dentro y fuera (false y false); escribir una entrada desde la regla funciona con o sin el cuerpo (readBack 9 y survived). Ninguna observación separa el cuerpo. Pendiente: otra hipótesis (p. ej. ver la versión del grafo) antes de implementarlo. |
| `AGGraphVerifyType` (`verify(type:)`) | `Attribute.verify(type:)`: detiene el programa si el valor no es de ese tipo | comprobación de tipo | `verify-wrong-type` (medido: aborto sin mensaje); test solo del caso correcto |
| `AGGraphAddInput` | `Graph.addInput(_:_:)` (dependencia explícita; opciones y token de Apple sin modelar) | dependencia añadida sin leer | `add-input` |
| `AGGraphCancelUpdate` | `Graph.cancelUpdate()` | cancelación cooperativa de la actualización en curso | `cooperative-cancel*`, `cancel-update-inside` |
| `AGGraphSetDeadline` (`withDeadline`) | `Graph.withDeadline(_:_:)` (instantes de `ContinuousClock`; Apple usa tics de mach) | plazo de la actualización, anidable | `deadline-nesting` |
| `AGGraphHasDeadlinePassed` | `Graph.hasDeadlinePassed` | comprobación de plazo | `deadline-if-needed` |
| `AGGraphCancelUpdateIfNeeded` | `Graph.cancelUpdateIfNeeded()` | cancela solo si el plazo ya venció; aborta fuera de una actualización | `deadline-if-needed`, `deadline-no-auto-cancel` |
| `AGGraphGetDeadline` | `Graph.deadline` (lectura pública) | plazo en curso | cubierto indirectamente por `deadline-nesting` (no se lee directamente) |
| `AGGraphUpdateWasCancelled` | `Graph.updateWasCancelled` | lectura de cancelación dentro de la regla | `cancel-update-inside` |

## Subgrafos (motor)

| Apple (AG) | SAG (motor) | Uso | Verificación |
|---|---|---|---|
| `AGSubgraphCreate` | `Graph.makeSubgraph(parent:)` | subgrafos de vista y de gestos | `subgraph-*` |
| `AGSubgraphCreate2` (`Subgraph(graph:attribute:)`) | fuera del motor, por decisión: el atributo dueño no tiene efecto observable medido | ninguno hoy | SwiftUI lo llama en 6 sitios (creación de elementos de `ForEach`, `LazyLayout`, `Table` y rotores de accesibilidad). Medido en Apple: guarda el ID del atributo como dueño; `owns` falso; invalidar el atributo o su contenedor no invalida el subgrafo; invalidar el subgrafo no marca como sucia la regla dueña. Reabrir cuando SAGCore implemente `ForEach` o `Lazy`: medir la destrucción del dueño antes de modelarlo. |
| `AGSubgraphSetCurrent` / `GetCurrent` | `Graph.withCurrent { … }` / `Subgraph.current` | ámbito de creación | `subgraph-*` |
| `AGSubgraphAddChild` / `AddChild2` | `Graph.addChild(_:to:)` (con etiqueta) | hijos y padre secundario | `subgraph-add-child-*`, `subgraph-dynamic-reorder` |
| `AGSubgraphRemoveChild` | `Graph.removeChild(_:from:)` | eliminación de hijos | `subgraph-remove-child`, `subgraph-remove-child-then-update` |
| `AGSubgraphInvalidate` | `Graph.invalidate(_:)` | invalidación | `invalidate-in-rule` |
| `AGSubgraphIsValid` | `Graph.isValid(_:)` | validez | `subgraph-*` |
| `AGSubgraphGetGraph` | `Subgraph.graph` | grafo del subgrafo | `shared-context-subgraphs` |
| `AGGraphUpdate` (subgraph flags) | `Graph.update(_:flags:)` | actualización por banderas | `is-dirty-partial-and-full-update`, `subgraph-flags-forEach-and-update` |

## Fuera de alcance (sin equivalente, a propósito)

| Apple (AG) | Motivo |
|---|---|
| `AGComparisonState` (`ComparisonState`) | fuera de alcance: solo aparece como argumento del callback de traza `compare_failed` (`AGTraceCallbacks`), y las trazas están fuera de la v1 | sin equivalente, a propósito | cabecera `AGTrace.h` |
| `AGSubgraphShouldRecordTree`, `BeginTreeElement`, `EndTreeElement`, `AddTreeValue` | Árbol de depuración: fuera de la v1 (medido en oráculo: `shouldRecordTree` conmuta a `true` con `setShouldRecordTree()`, pero no altera la ejecución ni dependencias) |
| `AGGraph…Profil…`, `ArchiveJSON`, `AddNamedTraceEvent` | Trazas y perfiles |
| `AGMakeUniqueID` (`makeUniqueID()`) | `makeUniqueID()` (global, process-wide, no cero, consecutivo; registro de grafos bajo su cerrojo) | identidad de vista en SAGCore | `unique-id` |
| `AGTypeGetKind`, `TupleElementOffset` | Metadatos de tipo: no son del grafo |

## Huecos abiertos (no en esta tabla todavía)

`AGGraphGetAttributeInfo` (medido: devuelve un descriptor interno de Apple, `AGAttributeType` con `self_id`, `value_id`, vtable y layout; el tipo no es el metadato del valor y el cuerpo no es nulo; sin equivalente; sin implementar).

## SAGCore (lo que usa la UI)

| Tipo / función | Qué es | Dónde |
|---|---|---|
| `GraphHost` | host del grafo de vista | Host |
| `ViewRenderer` / `HeadlessViewRenderer` | contrato de render y su versión sin plataforma | Host |
| `State`, `Binding`, `StoredLocation` | estado y enlace (`@State`) | Views |
| `EnvironmentValues`, `EnvironmentKey` | entorno | Environment |
| `PreferenceKey`, `PreferenceCombiner`, `PreferenceBridge` | preferencias | Preferences |
| `LayoutProxy`, `PrioritizedStack`, `FrameLayout`, `PaddingLayout` | layout | Layout |
| `DisplayListItem`, `DisplayListItemRule` | lista de dibujo | DisplayList |
| `AnimatableValueRule` | animación (solo lineal) | Animation |
| `GestureHost`, `TapRecognizer`, `ExclusiveRecognizer`, `SimultaneousRecognizer` | gestos (motor) | Gestures |

## Llamadores de la creación de indirectos en SwiftUI y SwiftUICore (2026-11-20)

- `AGGraphCreateIndirectAttribute2` (con tamaño): **ningún llamador** en SwiftUI ni en SwiftUICore (ni como importación ni en el desensamblado).
- `AGGraphCreateIndirectAttribute` (sin tamaño): SwiftUI la importa y la llama en **un** sitio, `AnySource.makeReusable(indirectMap:)`.
- SwiftUICore: no la llama.

Conclusión: en macOS 15.8, el uso real del motor en SwiftUI es la versión sin tamaño. La variante con tamaño no tiene
llamador en los binarios que tenemos, así que su aborto deja de ser prioritario.

**Aclaración (desensamblado de AttributeGraph):** `AGGraphCreateIndirectAttribute` y `AGGraphCreateIndirectAttribute2` son envoltorios de una sola función interna, `create_indirect_attribute(attribute, size: optional)`. La versión sin tamaño pasa el opcional vacío; la versión con tamaño pasa el opcional con valor. No hay una implementación vieja ni una nueva: es la misma ruta con un parámetro distinto, y el aborto medido con tamaño está dentro de esa ruta.

**Pista para `RuleContext.update(body:)` (desensamblado de AttributeGraph, sin medir todavía):** el cuerpo se ejecuta a través de `AGGraphWithUpdate(attribute, callback, context)`, que busca el nodo del atributo y llama a `AG::Graph::with_update(nodo, cuerpo)`. Esa ruta cambia la clave de actualización actual en TLS mientras corre el cuerpo y la restaura después. Hipótesis: dentro del cuerpo, `Graph.currentAttribute` y las dependencias se atribuyen al atributo del contexto. Para separarla de nuestras medidas hay que ejecutar el cuerpo desde fuera de la regla de ese atributo.

**Medido (update(body:), paso 1, Apple 15.8):** un contexto guardado de la regla A, usado con `update(body:)` desde la regla B, hace que el atributo actual dentro del cuerpo sea **A**, no B (`currentInside` = índice de A). Confirma que el cuerpo corre como parte de la actualización del atributo del contexto. Pendiente (paso 2): si las dependencias leídas dentro del cuerpo se atribuyen a A.

**Medido (update(body:), paso 2, Apple 15.8):** una dependencia leída dentro del cuerpo queda registrada en **A** (el atributo del contexto). Al cambiar la entrada, A se vuelve a ejecutar y B no (A pasa de 1 a 2 ejecuciones, B se queda en 1). Junto con el paso 1, `update(body:)` ejecuta el cuerpo como parte de A: el atributo actual y las dependencias son de A.
