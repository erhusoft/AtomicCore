# Diseño C4: subgrafos dinámicos y contenedores en SAGCore

Estado: propuesta de diseño, sin código. [O] = leído en los informes o en el código; [?] = inferido.
Fuentes: F4 = `SWIFTUICORE_FASE4_SUBGRAFOS.md`, F2 = `..._FASE2_CICLO_GRAPHHOST.md` §1.4, F3 = `..._FASE3_ATRIBUTOS_DE_VISTA.md`,
V2 = `..._CRUCE_CORE_MOTOR_V2.md`, C3 = `DISENO-C3-ENTRADAS-SALIDAS-VISTA.md`, FR = `DISENO-FRONTERA-CORE-UI.md` §4 fila C4,
SAG = firmas públicas de `SwiftAttributeGraph/Sources` (solo lectura). No repite C1-C3: se apoya en `GraphHost.inScope`,
`ViewInputs(base:owner:)` y `ViewOutputs` tal como están.

## 1. Qué hace Apple en C4

| Hecho | Detalle | Fuente |
|---|---|---|
| Quién crea | `DynamicContainerInfo.makeItem` (`Create2` x2, incl. `<DynamicLayoutViewAdaptor>`), `ForEachState.item(at:offset:)` (`Create2` x1); `DynamicViewList`/`DynamicViewContainer.updateValue` (`Create` x2 c/u), `SubviewsPhase`, `_ConditionalContent.Container.makeInfo` | [O] F4 §1 (Create 22: 8 de contenedores; Create2 3) |
| Secuencia | `GetCurrent` → `Create2` → `AddChild(padre, hijo)` → `ClearUpdate` → `SetCurrent(hijo)` → crear atributos → `SetCurrent(prev)` | [O] F4 §2 (`0x1e750f250/268/288/2bc`) |
| Padre | ForEach: subgrafo guardado en su estado (`[x27+0x68]`); contenedor: subgrafo previo/del contenedor | [O] campo, [?] semántica (F4 §2) |
| Desde dónde | Dentro de `updateValue` de una regla (`DynamicContainerInfo.updateValue`, `ForEachState.update`) | [O] nombres F4 §1-2; [?] que sea siempre en evaluación |
| Índice | `SetIndex(sg, posición)` en `DynamicContainerInfo.updateValue`; solo lo consume el árbol de depuración | [O] F4 §2; [?] «solo depuración» |
| Validez | `IsValid` 47: ForEach 16 (`update` 7, `evictItems` 3), `DynamicViewList.updateValue` 8; `IsAncestor` 2 en `DynamicViewList` | [O] F4 §1 |
| Retirada inmediata | `eraseItem`: `Apply(0x6)` + `Invalidate` (`0x1e750fc7c/88`) | [O] F4 §3, §4, §7.1 |
| Retirada diferida | `eraseItem`: `Apply` + `RemoveChild` (`0x1e750fd08/18`) + `Array.append` (`0x1e750fccc`); el elemento se guarda para reinsertarlo | [O] F4 §7.1 |
| Reinserción | `unremoveItem`: `AddChild` + `Apply(0x2)` (`AGSubgraphRef.didReinsert`) | [O] F4 Resumen 3, §3 |
| Fin | `DynamicContainerInfo.destroy()`: `Apply` + `Invalidate` (`0x1e7510060`) | [O] F4 §4, §7.1 |
| Recuentos | Invalidate 31 (contenedores/listas 12, ForEach 7), RemoveChild 15 (ForEach 7, dinámicos 4), Apply 56 (dinámicos 20, ForEach 15) | [O] F4 §1, §4 |
| Efecto AG | Invalidar un padre invalida los hijos del mismo contexto; un hijo desenganchado (`RemoveChild`) ya no cuelga de él | [O por PHASE13 vía F4 §4]; [?] para el desenganchado |

Riesgo de Apple [O F4 §7.1, ? en ejecución]: un desenganchado cuya transición no acaba sobrevive al contenedor (§4, decisión 2).

## 2. Tipos propuestos (`Sources/SAGCore/`, un tipo por archivo)

| Tipo (archivo) | Responsabilidad | Firma |
|---|---|---|
| `DynamicItem<ID>` (`DynamicItem.swift`) | Entrada de un elemento: clave, su subgrafo dueño, sus salidas C3 y su estado | `@_spi(Host) public struct DynamicItem<ID: Hashable> { public let id: ID; public let subgraph: Subgraph; public internal(set) var outputs: ViewOutputs; public internal(set) var phase: DynamicItemPhase }` |
| `DynamicItemPhase` (`DynamicItemPhase.swift`) | `inserted` (enganchado al padre) o `removed` (desenganchado, pendiente de reinsertar o terminar) | `@_spi(Host) public enum DynamicItemPhase { case inserted, removed }` |
| `DynamicRemoval` (`DynamicRemoval.swift`) | Modo de retirada que elige la UI | `@_spi(Host) public enum DynamicRemoval { case immediate, deferred }` |
| `DynamicContainer<ID>` (`DynamicContainer.swift`) | Conjunto de elementos vivos por clave, en orden; crea, reordena, retira, reinserta y destruye | ver abajo |

```
@_spi(Host) public final class DynamicContainer<ID: Hashable> {
  public init(graph: Graph, parent: Subgraph, inputs: ViewInputs,
              make: @escaping (ID, ViewInputs) -> ViewOutputs)          // parent = inputs.owner [?]
  public var items: [DynamicItem<ID>] { get }                            // orden actual, solo .inserted
  public var removedItems: [DynamicItem<ID>] { get }                     // .removed, en orden de retirada
  public func update(ids: [ID], removal: DynamicRemoval = .immediate)    // diff por clave, iterativo
  public func reinsert(_ id: ID) -> Bool                                 // .removed -> .inserted
  public func finishRemoval(_ id: ID)                                    // invalida un .removed
  public func destroy()                                                  // invalida insertados y retirados
  package var onApply: ((Subgraph, AttributeFlags) -> Void)?             // traza para tests (como C1)
}
```
Cómo recibe cada elemento su dueño y sus entradas/salidas (creación, patrón F4 §2-3):
```
let sg = context.makeSubgraph(parent: parent)            // = Create + AddChild(padre, hijo) en un paso
let outs = GraphHost.inScope(of: sg, in: graph) {        // ClearUpdate; GetCurrent; SetCurrent(sg) ... restaurar
  make(id, ViewInputs(base: inputs.base, owner: sg))     // mismas entradas comunes (IDs), dueño nuevo
}
```
`ViewInputs` no cambia: `base` del contenedor (sin nodos nuevos), `owner = sg`; las `ViewOutputs` quedan en el ítem, sin flag `0x1` [?].

## 3. Identidad

- La clave `ID` es la identidad; nunca el índice. Índice interno `[ID: Int]` (posición en `items`) reconstruido en
  cada `update`. `update(ids:)` recorre la lista nueva una vez (bucle, sin recursión): clave conocida e `.inserted` →
  reutiliza `DynamicItem` (mismo `Subgraph`, `make` no se llama); clave en `removedItems` → `reinsert`; clave nueva
  → crea (§2); claves ausentes → retiradas según `removal` (§4).
- Cambio de orden sin cambio de clave: solo se reordena el array; **no** se crean ni invalidan subgrafos, `nodeCount`
  y `liveSubgraphCount` no cambian. Apple apunta la posición con `SetIndex` [O F4 §2], que solo usa el árbol de
  depuración [?]; SAGCore no lo necesita (el orden vive en `items`).
- Claves duplicadas: decisión 3. Cambio de valor con la misma clave: lo propaga el grafo por lo que `make` leyó [?].

## 4. Retirada

| Paso | Inmediata (`.immediate`) | Diferida (`.deferred`) |
|---|---|---|
| Aviso | `forEach(in: sg, flags: willRemoveAndInvalidateFlags /*0x6*/)` | `forEach(in: sg, flags: removableFlag /*0x2*/)` |
| Acción | `invalidate(sg)`; se quita de `items` | `removeChild(sg, from: parent)`; pasa a `removedItems` |
| Reinserción | — | `addChild(sg, to: parent)` + `forEach(flags: 0x2)`; vuelve a `items` en la posición que dicta `update` |
| Fin | — | `finishRemoval(id)`: `forEach(0x6)` + `invalidate(sg)` |

Qué muere y qué sobrevive:
- Inmediata: el subgrafo del elemento y sus descendientes del mismo contexto (doc de `invalidate`, [O] SAG). Los demás
  elementos, el padre y las entradas comunes (en `globalSubgraph`) sobreviven.
- Diferida: el subgrafo sigue vivo y valido (`isValid == true`), sin padre en el DAG; su único dueño es el contenedor.
- `destroy()` y la muerte del padre: invalida cada `.inserted` y cada `.removed`. Como un desenganchado ya no muere con
  el padre, el contenedor se suscribe con `graph.observe(parent, onInvalidate:)` y en el aviso invalida los
  `removedItems` [?] (decisión 2).
- Dentro de una regla, `invalidate` solo marca *falling* y libera al acabar la actualización [O doc SAG].
Comprobaciones de `nodeCount`: (a) `update(ids: [])` inmediato → `nodeCount` y `liveSubgraphCount` vuelven a la base
previa a crear el contenedor; (b) retirada diferida de todos + `destroy()` → base; (c) diferida + invalidar el padre
sin `destroy()` → base (prueba del observador); (d) reordenar → sin cambios.

## 5. API del motor por parte (firmas públicas exactas, [O] grep SAG)

| Parte | AG en Apple | SAG |
|---|---|---|
| Crear elemento con padre | `Create`/`Create2` + `AddChild` | `GraphContext.makeSubgraph(parent: Subgraph? = nil) -> Subgraph` (o `Graph.makeSubgraph(parent:context:)`) |
| Instalar dueño | `ClearUpdate/GetCurrent/SetCurrent/SetUpdate` | `GraphHost.inScope(of:in:_:)` (C1, sobre `Subgraph.current`, `Graph.clearUpdate()`, `Graph.setUpdate(_:)`) |
| Aviso antes de retirar | `Apply(0x2/0x6)` | `Graph.forEach(in: Subgraph, flags: AttributeFlags, _ body: (AnyAttribute) -> Void)` |
| Retirada inmediata | `Invalidate` | `Graph.invalidate(_ subgraph: Subgraph)` |
| Retirada diferida | `RemoveChild` | `Graph.removeChild(_ child: Subgraph, from parent: Subgraph)` |
| Reinserción | `AddChild` | `Graph.addChild(_ child: Subgraph, to parent: Subgraph)` |
| Validez / pertenencia | `IsValid`, `IsAncestor` | `Graph.isValid(_:) -> Bool`, `Graph.isAncestor(_:of:) -> Bool` |
| Muerte del padre | `AddObserver` | `Graph.observe(_ subgraph: Subgraph, onInvalidate: @escaping () -> Void) -> SubgraphObservationToken` |
| Recuentos | `GetCounter` | `Graph.nodeCount`, `Graph.liveSubgraphCount`, `Graph.counter(for:)` |

Falta en el motor (a `NECESITA-DEL-MOTOR.md`, sin emular):
1. `AGSubgraphCreate2(graph, attribute)`: subgrafo asociado a un atributo (V2 #69, medido solo en Apple, `valid=[true,false]`).
   C4 no lo emula: el dueño es el contenedor. Pregunta a medir: ¿muere el subgrafo al morir el atributo?
2. `AGSubgraphRemoveChild` sin oráculo (V2 #46, escenario E6): validez de un hijo con 0 padres y si `invalidate` del
   padre lo alcanza. C4 lo cubre con tests propios; hace falta medir contra Apple.
3. `AGSubgraphSetIndex/GetIndex` (V2 #81, #99): sin firma; no bloquea. 4. `Graph.parent(of:)`/`children(of:)` son
internos [O]: los tests usan `isAncestor`. (`AddChild2` con tag es de C9.)

## 6. Límites

Fuera de C4: animación de inserciones/retiradas (quién decide `.deferred` y cuándo llama a `finishRemoval`; C9),
layout de contenedores (`DynamicLayoutViewAdaptor`, `GetInputValue`, `AddInput` de `makeContainer`; C7), preferencias de
los hijos (C6), display list (C8), `_ViewList`/`multiModifier`/`Subviews`, caché con expulsión de ForEach
(`evictItems`), `_ConditionalContent` (otra ruta, mismo patrón [?]), `AnyView` y el árbol de depuración (`Tree*`).
Qué hace la UI (SAGUI): implementa `ForEach`/listas extrayendo las claves (`Identifiable`/`id:`), crea un
`DynamicContainer` dentro del `make` de su vista con `inputs` de C3, llama a `update(ids:removal:)` cuando cambian los
datos (dentro de `runTransaction` o desde una regla) y lee `items[i].outputs`. No toca `Subgraph`, ni `addChild`,
ni `invalidate` directamente [?].
## 7. Orden de implementación (TDD, un commit por paso, para Gemini)

1. **`DynamicItem` + `DynamicItemPhase` + creación.** Test rojo: contenedor sobre `rootSubgraph` con `make` que crea
   1 regla por clave; `update(ids: [a, b, c])` → 3 subgrafos, `isAncestor(parent, of: item.subgraph)`, regla de cada
   ítem dentro de su subgrafo, `Subgraph.current` restaurado, `nodeCount == base + 3`, `liveSubgraphCount == base + 3`.
2. **Identidad y retirada inmediata (`DynamicRemoval`).** Test rojo: `update([c, a, b])` mantiene los tres `Subgraph`
   y no llama a `make` (contador); `update([a])` → traza `onApply` con `0x6` para b y c, `isValid == false`;
   `update([])` → `nodeCount`/`liveSubgraphCount` en la base; 20.000 claves creadas y retiradas sin recursión
   (bucle; mismo umbral que AGENTS §2.1).
3. **Retirada diferida, reinserción y `destroy`.** Test rojo: `update([], removal: .deferred)` → `removedItems.count == 3`,
   `isValid == true`, `isAncestor(parent, of:) == false`, traza `0x2`; `update([b])` reinserta b (mismo `Subgraph`,
   `addChild`, `0x2`); `finishRemoval(a)` → inválido; `destroy()` → base; variante: invalidar el padre con retirados
   pendientes → base (observador). Retirada pedida desde una `makeStatefulRule`: base tras la actualización.
## 8. Riesgos y decisiones abiertas

1. **Contenedor como objeto o como regla.** Apple lo actualiza en `updateValue` de una regla [O nombres]. Recomiendo
   objeto `@_spi(Host)` con `update` llamable desde una regla o desde `runTransaction`; el paso 3 prueba la llamada
   dentro de una regla. Convertirlo en `StatefulRule` cuando C5/C7 lo pidan.
2. **Dueño de los desenganchados.** Apple deja una posible fuga [O F4 §7.1]. Recomiendo seguir Apple (`removeChild`)
   + observador del padre que invalida `removedItems`. Si el motor no permite `invalidate` dentro del aviso, anotarlo
   en NECESITA y, mientras, no desenganchar (dejar el ítem colgado y marcado `.removed`), lo que es más seguro.
3. **Claves duplicadas.** Comportamiento de Apple no medido [?]. Recomiendo `assert` + primera aparición gana.
4. **Padre del elemento.** `inputs.owner` frente a un subgrafo propio del contenedor [? F4 §2]. Recomiendo
   `inputs.owner` (un subgrafo menos); si C9 necesita animar el bloque entero, añadir uno propio.
5. **`Create2` ausente.** Recomiendo no emularlo; registrar y medir si el subgrafo de Apple muere con su atributo.

[?] pendientes: padre exacto de `makeItem`/`ForEachState.item` y 2.º argumento de `Create2` (F4 §8); efecto de
`SetIndex` fuera de depuración; retirado diferido con transición cancelada; claves duplicadas; `removeChild` a 0 padres (E6).
