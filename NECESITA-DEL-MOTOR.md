# Lo que SAGCore necesita del motor (`SwiftAttributeGraph`)

Política: `SAGCore` consume `SwiftAttributeGraph` (`master`) en modo **solo lectura**. Cuando falta una API o un detalle de comportamiento, se anota aquí con la función, el caso de uso en `SAGCore`, el informe de Apple que la respalda y la alternativa temporal usada.

## 1. Encontradas durante C1 (Host mínimo, `GraphHost` / `GraphHost.Data`)

En `master` (`4925728`), el motor ya incorpora `makeSharedContext()`, `GraphContext.context` (`SetContext`/`GetContext`), `GraphContext.setInvalidationCallback`, `Subgraph.current`, `Graph.clearUpdate()`/`setUpdate(_:)`, `Graph.graph(of:)` y `counter(for:)` [O]. No hubo bloqueantes en C1; se registran tres huecos menores:

| # | API / Comportamiento en el motor | Caso de uso en `SAGCore` | Informe de Apple que lo respalda | Alternativa temporal en `SAGCore` |
|---:|---|---|---|---|
| 1 | **RESUELTO en el motor** (commit `25dabce` en master de `/Users/erhusoft/SwiftAttributeGraph`). Comportamiento medido en Apple: crear un atributo con `Subgraph.current == nil` aborta con EXIT=133 (`Fatal error: attempting to create attribute with no subgraph`), tanto dentro como fuera de un apply. Fuente: probe aislado `subgraph-create-with-nil-current` en NativeProbe (commit `9b88623` del motor); se mide con el código de salida, no con el mensaje. Nuestro motor ahora aborta igual (precondition en `Graph.swift`, código de salida 133). | `GraphHost.inScope(of:in:_:)` al restaurar `previous == nil` tras el patrón `ClearUpdate; GetCurrent; SetCurrent; crear; SetCurrent(previous); SetUpdate`. | `FASE4_SUBGRAFOS.md` §2-3 (70/78 funciones), `PRUEBA_VERTICAL_MOTOR.md` Caso 3 («Improvisado»). | `SAGCore` sigue sin crear atributos tras `Subgraph.current = nil`; `GraphHost.inScope` ya lo cumple. |
| 2 | `Graph.graphContext(of:)` solo tiene sobrecarga pública para `Subgraph` y `Attribute<Value>`, pero **no** para `AnyAttribute`. | Recuperar el `GraphContext` (y su `GraphHost` vía `context.context`) a partir de un `AnyAttribute` borrado de tipo (p. ej. en `graphInvalidation(from: AnyAttribute?)` o en `AGSubgraphApply`). | `FASE2_CICLO_GRAPHHOST.md` §1.3 (`GraphHost.graphInvalidation(from: AGAttribute?)`: `AGGraphGetAttributeGraph` + `AGGraphGetContext`), `CRUCE_CORE_MOTOR_V2.md` #11, #33. | Si se tiene `Attribute<T>`, usar `graph.graphContext(of: attr)`; con `AnyAttribute` haría falta `Graph.subgraph(of: AnyAttribute)` público o `graph.graphContext(of: AnyAttribute)`. |
| 3 | `GraphContext.isInvalidated` es `internal` (`private(set) var isInvalidated = false`). | Comprobar en tests o diagnósticos del host si el `GraphContext` ya fue invalidado tras `AGGraphInvalidate` (`context.invalidate()`). | `FASE2_CICLO_GRAPHHOST.md` §1.4 (`AGGraphInvalidate` en `GraphHost.invalidate()`), `CRUCE_CORE_MOTOR_V2.md` #75. | `GraphHost.isInvalidated` lleva el estado en el host y los tests comprueban además que `context.setNeedsUpdate()` tras `context.invalidate()` deja `context.counter(for: .contextNeedsUpdate) == 0`. |

## 2. Previstas para siguientes piezas (C2–C9, según `DISENO-FRONTERA-CORE-UI.md` §4 y `CRUCE_CORE_MOTOR_V2.md` §3)

- **`AGSubgraphCreate2(graph, attribute)` y `AGSubgraphAddChild2(parent, child, tag)` (C3, contenedores dinámicos / `ForEach` / gestos):** `makeSubgraph` no asocia atributo propietario y `addChild` no recibe `tag` (`FASE4` §1-2, `V2` #55 y #69).
- **`AGGraphGetValueState` (C2/C9, `updateOutputsAsync` y `changedBodyProperties`):** el motor tiene `hasValue(of:)`, pero no la máscara de bits `AGValueState` (`0x11`, `SelfModified`, etc.; `FASE2` §3.2, `FASE3` §4, `V2` #53).
- **`AGGraphWithUpdate` (C6, layout de texto `SizeFittingTextLayoutComputer`):** 11 sitios en layout (`FASE2` §3.4, `V2` #50).
- **`AGCompareValues` modos `0x103` y `0x102` (C4, `EnvironmentKey._valuesEqual`):** 49 sitios en entorno (`FASE5` §3-4, `V2` #28; hoy medido `0x302` con `Comparison.equatableUnlessPOD`).
- **`AGGraphWithMainThreadHandler` y `AGGraphHasDeadlinePassed` (C9, `updateOutputsAsync` y cancelación por deadline):** 1 sitio cada una (`FASE2` §3.2-3.3, `V2` #107, #116).
