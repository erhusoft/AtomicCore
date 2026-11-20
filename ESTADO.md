# Estado de `SAGCore`

## 1. Qué hay construido
- **Esqueleto del paquete (`Package.swift`)**: Swift 6.2, sin `unsafeFlags`, dependencia local a `../SwiftAttributeGraph` (`master`, `4925728`), librería `SAGCore` y suite `SAGCoreTests` (`swift-testing`).
- **C1 Host mínimo (`Sources/SAGCore/`)**:
  - `GraphHost` y `GraphHost.Data` ([GraphHost.swift](file:///Users/erhusoft/SwiftUICore/Sources/SAGCore/GraphHost.swift)): contexto compartido (`makeSharedContext()`), puntero opaco al host (`context.context`), `globalSubgraph`, subgrafo hijo `rootSubgraph` (`makeSubgraph` + `addChild`), y los 7 atributos raíz en `globalSubgraph` con `GraphHost.inScope` (`ClearUpdate; GetCurrent; SetCurrent; crear; restaurar; SetUpdate`, [O] FASE2 §1.1, FASE4 §2-3, FASE5 §2).
  - Ciclo de actualización y transacciones: `setNeedsUpdate(mayDeferUpdate:values:)` explícito (único camino que levanta `needsUpdate`, [O] FASE2 §2.1), callback diferido en `GraphContext` drenado al leer una regla raíz (`readRootOutput`), `asyncTransaction` + `flushTransactions` y `runTransaction` ([O] FASE2 §2.3, §3.1, §3.3).
  - Destrucción y desinstanciación: `GraphHost.invalidate()` y `Data.invalidate()` en el orden exacto de FASE2 §1.4 / FASE4 §4 (`forEach(flags: 0x4)` -> `Update.begin()` -> `invalidate(globalSubgraph)` -> `context.context = nil` -> `context.invalidate()` -> `Update.end()`), y `uninstantiate(immediately:)`.
  - Tipos de soporte (1 por archivo, `@_spi(Host) public` / `public`): `Time`, `EnvironmentValues`, `Transaction`, `VersionSeed`, `PreferenceKeys`, `ViewRendererHostProperties`, `GraphMutation` (`EmptyGraphMutation`, `ClosureGraphMutation`), `Update`.
  - Callback de invalidación entre contextos (`setInvalidationCallback`) omitido en C1 a propósito: solo se dispara entre dos contextos con aristas cruzadas (`LECTURA_CALLBACK_INVALIDACION.md` [O]); se conectará en C6 (`PreferenceBridge`; antes C5).

## 2. Qué se probó (`Tests/SAGCoreTests/GraphHostTests.swift`, 5 tests, EXIT=0)
1. `creationBuildsContextTwoSubgraphsAndSevenGlobalHostInputsWithFASE4ScopePattern`: contexto compartido, puntero `GraphHost.from(context:)`, `globalSubgraph` + hijo `rootSubgraph`, restauración de `Subgraph.current`, `counter(for: .nodes) == base + 7` y `.subgraphs == base + 2`.
2. `updateCycleWithExplicitSetNeedsUpdateDeferredCallbackTransactionAndRootRuleRead`: `asyncTransaction` + `setNeedsUpdate` + `flushTransactions`; lectura de input no drena callback (`0`); primera lectura de regla raíz drena callback (`1`) antes de evaluar la regla y baja `needsUpdate` a `0`; `runTransaction` actualiza sin disparar callback.
3. `destructionFollowsFASE2OrderAndReturnsNodesAndSubgraphsToBase`: verifica el orden exacto `apply(0x4)` -> `Update.begin` -> `invalidate(globalSubgraph)` -> `invalidate(rootSubgraph)` -> `clearContext` -> `invalidateGraphContext` -> `Update.end`, y que `counter(for: .nodes)`, `nodeCount` y `.subgraphs` vuelven a la base.
4. `deinitInvalidatesHostAndReturnsNodeCountToBase`: al liberar `GraphHost`, `deinit` ejecuta `invalidate()` y devuelve nodos y subgrafos a la base.
5. `uninstantiateFreesChildSubgraphRecreatesItAndPreservesSevenGlobalInputs`: invalida el subgrafo hijo, recrea uno nuevo bajo `globalSubgraph` y conserva los 7 inputs globales.

## 3. Qué queda en `[?]`
- Representación interna definitiva de `Time` (`seconds: Double`), `EnvironmentValues` (`PropertyList` + `Tracker` en C5; antes C4), `Transaction` (`PropertyList` en C5/C9; antes C4/C8), `PreferenceKeys` (con `PreferenceKey.Type` en C6; antes C5) y los bits exactos de `ViewRendererHostProperties`.
- Si `updateSeed` y `transactionSeed` en `GraphHost.Data` son `VersionSeed` o `UInt32` directo, y si `isHiddenForReuse` es `Bool` ([?] FASE2 §1.1 / FASE5 §2).
- Qué método concreto de vtable (`+0xc0`) invoca el closure #1 del update callback en Apple ([?] FASE2 §1.3, §6 Q1).
- Orden padre/hijo en `AGSubgraphApply` nativo frente a `Graph.forEach(in:flags:)` del motor ([?] FASE4 §6).

## 4. Pasos (numeración decidida por el dueño)
- **C1** = host mínimo (creación, actualización básica, destrucción): HECHO.
- **C2** = ciclo de actualización completo del host (render, transacción, reintento por continuación): HECHO en C2a (commit 44f23d3). Queda fuera a propósito el render asíncrono (`updateOutputsAsync`, `WithMainThreadHandler`, `HasDeadlinePassed`).
- **C3** = entradas y salidas de vista (`GraphInputs`, `ViewInputs`, `GraphValue`, `ViewOutputs`, `makeRootView`): HECHO (commits cfaedec, c4749a8, c30d7aa). Diseño en `DISENO-C3-ENTRADAS-SALIDAS-VISTA.md` (sin seguimiento en git). (Antes «C2 `_makeView`, entradas/salidas y reglas de vista primitivas», según `DISENO-FRONTERA-CORE-UI.md` §4, junto con los 12 atributos + 2 offsets de `ViewGraph.init(rootViewType:requestedOutputs:)` (FASE2 §1.2, FASE3 §1-5): `_GraphValue<V>`, `_GraphInputs`, `_ViewInputs`, `_ViewOutputs`, `View`, `EmptyView`, `TupleView`, `ModifiedContent` y `StaticBody`.)
- **C4** = subgrafos dinámicos y contenedores (`ForEach`, `DynamicContainer`): HECHO (commits 531957e, 56cc0e6, 10f0e34). Diseño en `DISENO-C4-SUBGRAFOS-DINAMICOS.md` (sin seguimiento en git). (Antes C3.)
- **C5** = entorno + `@State`/`DynamicProperty`: HECHO en 3 pasos (a4457a7, 40a01c5, b54c240) y corregido en 002bbf3 (`StoredLocation.init(initialValue:host:signal:)` con `GraphHost?` y `WeakAttribute<Void>`, medido por desensamblado). Diseño en `DISENO-C5-ENTORNO-ESTADO.md` (commit 445aae2). Pendiente de C5: `DynamicPropertyCache` (dentro de la vista) y el puente de preferencias, que pasan a C6. El modo `equatableAlways` del motor está en `master` (`b655237` / `d0dbc6c`). (Antes C4.)
- **C6** = preferencias: HECHO (commits e89dc1e para los pasos 1–4 y 6; f3ea729 para el paso 5, callback entre contextos). Diseño en `DISENO-C6-PREFERENCIAS.md` (2645fb1, corregido en 8bcbd13). Tipos: `PreferenceKey`, `PreferenceCombiner`, `PreferenceBridge`, `PreferenceSeedCut`, `PreferenceChangeGate`. La integración con `ViewGraph` queda para C10. (Antes C5.)
- **C7** = layout: HECHO (commits f7d7a86 a 4a1f02d, y el registro de medidas 5409259). Incluye `LayoutComputer` por identidad y generación, `ViewSizeCache` (3 entradas, FIFO), mutación en sitio que limpia la caché, `LayoutProxy` (lector explícito), `SizeThatFitsMeasurer`, padding, marco fijo y con mínimo y máximo (`FrameLayout.constrained`), stacks con prioridad en ambos ejes (`PrioritizedStack`, medido en SwiftUI), y colocación centrada en el eje transversal (medida para el horizontal). Diseño en `DISENO-C7-LAYOUT.md`. Límite residual, no pendiente: la política de la caché de tamaño (`Cache3`) no es medible con la sonda actual. H3 (`WithUpdate`) aplazado a C10. (Antes C6.)
- **C8** = display list: pendiente. (Antes C7.)
- **C9** = animación y gestos: pendiente. (Antes C8.)
- **C10** = render host abstracto: pendiente. (Antes C9.)
