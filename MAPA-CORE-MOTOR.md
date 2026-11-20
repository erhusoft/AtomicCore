# Mapa de llamadas: SAGCore → motor (`SwiftAttributeGraph`)

Propósito: cada llamada que SAGCore hace al motor, con su contraparte de Apple y la cobertura del oráculo (`NativeProbe/run.py`, 135 escenarios iguales a Apple en debug y release). Si una llamada no tiene cobertura, su comportamiento es nuestro y no de Apple.

Leyenda: **Cubierta** = hay escenario del oráculo que la compara con Apple. **Parcial** = el escenario cubre una parte del uso. **Sin cubrir** = no hay escenario que la compare.

| API del motor | Dónde la usa SAGCore | Contraparte Apple (fase) | Oráculo (escenarios) | Estado |
|---|---|---|---|---|
| `makeInput`, `setValue`, `value(of:)` | `GraphHost`, `State`, `StoredLocation`, `DisplayListItemRule`, tests de todas las capas | FASE2, FASE3 | `direct-edge-*`, `dynamic`, `cut`, `initial-value-no-first-write` | **Cubierta** |
| `makeRule`, `makeStatefulRule` | `State`, `PreferenceBridge`, `PreferenceCombiner`, `DisplayListItemRule`, `AnimatableValueRule` | FASE2 §3, FASE8 §2 | `stateful-no-write-cut`, `stateful-unread-input`, `stateful-has-value-and-revert` | **Cubierta** |
| `changedValue`, `value(of:)` con cambio | `GraphHost.updatePreferences` (C6, modelo) | FASE6 §4 | `direct-edge-equal-and-different-write` | **Cubierta** |
| `invalidate`, `invalidateValue` | `GraphHost.invalidate`, `DynamicContainer`, `StoredLocation`, `DisplaySeed` | FASE2 §1.4, FASE4 §4 | `invalidate-in-rule`, `indirect-source-invalidated` | **Cubierta** |
| `mutateBody(of:as:invalidating:)` | `PreferenceBridge.addChild/removeChild` (C6) | FASE6 §4 (`MutateAttribute` invalidando) | `mutate-body-and-invalidate-value`, `write-in-rule-mutate-body-invalidating` | **Cubierta** |
| `clearUpdate` / `setUpdate` | `GraphHost.render`, `GraphHost+WithUpdate` (C10), `AnimatableValueRule` (C9) | FASE9 §1 #4 | `clear-set-update`, `clear-set-update-nested-reverse` | **Cubierta** |
| `anyInputsChanged(excluding:)` | `DisplayListItemRule` (C8) | FASE8 §3.2 | `any-inputs-changed`, `any-inputs-changed-offset-edge`, `any-inputs-changed-first-eval-before-read` | **Cubierta** |
| `inputValue(of:for:)` (lector explícito) | `LayoutProxy` (C7) | FASE7 §2 | `get-input-value-explicit-reader`, `get-input-value-dup-prune`, `get-input-value-non-rule-reader` | **Cubierta** |
| `WeakAttribute.value` dentro y fuera de regla | `PreferenceCombiner` (C6), `SizeThatFitsMeasurer` (C7) | FASE6 §2, FASE7 §4 | `weak-attribute-in-rule`, `weak-attribute-outside-rule`, `weak-read-after-child-invalidate`, `weak-multiple-on-same-child` | **Cubierta** |
| `setInvalidationCallback`, `makeSharedContext` | `GraphHost` (C1), puente entre contextos (C6) | FASE2 §5, LECTURA_CALLBACK §1-5 | `shared-context-invalidation-callback`, `shared-context-update-callback`, `shared-context-needs-update` | **Cubierta** |
| `counter(for:)` | `GraphHost` (tests de nodos y subgrafos) | FASE2 §1.4 | `get-counter`, `get-counter-context` | **Cubierta** |
| `makeMap` | `CachedEnvironment` (C5) | FASE5 §3 | `map-and-property-wrappers` | **Parcial** (un solo escenario) |
| `makeSubgraph`, `addChild` | `GraphHost.rootSubgraph`, `DynamicContainer` (C4) | FASE4 §2-3 | `subgraph-add-child-owner`, `subgraph-add-child-secondary-parent`, `subgraph-add-child-secondary-parent-reverse` | **Parcial** (sin el caso de hijos dinámicos en diferido) |
| `removeChild` y eliminación diferida | `DynamicContainer` (C4) | FASE4 §5 | Escenario `subgraph-remove-child` (validez del hijo tras quitarlo e invalidar al padre), native y propio iguales, 136 trazas en 6 pasadas. Cubre solo la validez; no el orden de eliminación en la actualización | **Parcial** (un escenario) |
| `update(subgraph, flags:)` | `GraphHost.updateOutputs` (C2, C10) | FASE2 §3.2 | `is-dirty-partial-and-full-update`, `is-dirty-flags-*`, `subgraph-remove-child-then-update` | **Cubierta** |
| `setNeedsUpdate` | `GraphHost.setNeedsUpdate` (C2), `HeadlessViewRenderer` (C10) | FASE2 §2.1 | `shared-context-needs-update`, `shared-context-update-callback`, `context-update-callback`, `context-update-callback-on-write` | **Cubierta** |

## Lectura
- **Cubiertas (la mayoría del motor que usa el núcleo)**: lecturas, escrituras, reglas con estado, invalidación, mutación de cuerpo, `clearUpdate`/`setUpdate`, `anyInputsChanged`, lector explícito, débiles, callback entre contextos y contadores.
- **Parciales**: `makeMap`, subgrafos con hijos (`addChild`) y `setNeedsUpdate`. Hay que añadir escenarios.
- **Sin cubrir**: eliminación diferida de hijos (C4) y la actualización explícita de subgrafos con flags (C2/C10). Estos dos son los de más riesgo: afectan a la lista dinámica y al ciclo de render.

## Próximo paso (propuesto)
1. Añadir al oráculo los escenarios que faltan: eliminación diferida con `removeChild`, `update` con flags, y más casos de `makeMap`.
2. Confirmar contra el oráculo los que hoy dicen «por confirmar».
