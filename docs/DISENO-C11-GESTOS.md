# Diseño C11: motor de gestos (en SAGCore; los gestos concretos van a SAGUI)

Estado: diseño, sin código. Fuentes [O]: `NativeAttributeGraphBackendProbe/core/SWIFTUICORE_FASE2_CICLO_GRAPHHOST.md` (§1.2, GestureGraph con su propio `Data`), `SWIFTUICORE_FASE4_SUBGRAFOS.md` (§1 gestos: `AddChild2` con padre secundario, `SetCurrent` de `_GestureOutputs.reallyWrap`; §3 creadores sin invalidador local), `DISENO-FRONTERA-CORE-UI.md` (fila «Gestos»). `[?]` = no medido.

## 1. Alcance
- Dentro (SAGCore): el grafo de gestos, los envoltorios de respuesta con padre secundario, el envío de eventos al grafo de gestos, y los gestos de composición que el núcleo define (`TapGesture`, `ExclusiveGesture`, `SimultaneousGesture`).
- Fuera (SAGUI): `DragGesture`, `LongPressGesture`, `SequenceGesture` y cualquier gesto concreto de plataforma.

## 2. Qué mide Apple [O]
1. **Grafo propio**: `GestureGraph` tiene su propio `GraphHost.Data` y se destruye con su propio `deinit` (`GestureGraph.deinit`, FASE2 §1). No comparte grafo con la vista.
2. **Envoltorio con padre secundario**: `AnyGestureResponder.makeWrappedGesture` y `DefaultLayoutViewResponder.makeGesture` crean subgrafos con `AddChild2` (padre secundario, opción 1 en los 8 sitios) (FASE4 §1, §3).
3. **Instalación**: `_GestureOutputs.reallyWrap` pone el subgrafo actual con `SetCurrent` (78 de 236 `SetCurrent` del binario) (FASE4 §1).
4. **Creadores sin invalidador local**: `AnyGestureResponder.makeWrappedGesture`, `DefaultLayoutViewResponder.makeGesture`, `LayoutGestureBox.willSendEvents` y `ViewGraph.sendEvents` crean subgrafos que no se invalidan en la misma función; dependen de su padre (FASE4 §3, punto 5).
5. **Eventos**: `ViewGraph.sendEvents` envía a `LayoutGestureBox.willSendEvents`, que entra en el grafo de gestos (FASE4 §3).

## 3. Decisiones
- **D1. Grafo de gestos separado**: `GestureHost` es un `GraphHost` propio, creado con su propio contexto compartido, como en Apple (punto 1). Así un gesto no puede corromper el grafo de vistas.
- **D2. Padre secundario, no copia; corregido con la medida**: un envoltorio de gesto se añade a su vista con `addChild`. El oráculo mide (`subgraph-add-child-secondary-parent` y `-reverse`, `valid=[true, false, false]` en ambos órdenes) que **invalidar cualquiera de los dos padres invalida al hijo**. La versión anterior («válido mientras cualquiera de sus padres lo esté») era incorrecta.
- **D3. Destrucción con dueño**: el `GestureHost` muere con su `deinit`, y sus nodos y subgrafos vuelven a la base (principio 2 de AGENTS.md).
- **D4. Composición en el núcleo**: `TapGesture`, `ExclusiveGesture` y `SimultaneousGesture` se implementan como respondedores combinados en SAGCore. Son los que Apple tiene en el núcleo (FASE1 inventario).
- **D5. Sin reloj del sistema**: el tiempo de un gesto llega del host, igual que en la animación (C9, D3).

## 4. Lo que el motor debe ofrecer
Ya medido contra Apple: padre secundario (`subgraph-add-child-secondary-parent*`), destrucción de subgrafos (`subgraph-remove-child*`), `SetCurrent` y `GetCurrent` (escenarios de subgrafo), `ClearUpdate`/`SetUpdate` (`clear-set-update*`), y el callback entre contextos (`shared-context-*`), que el grafo separado necesita si los dos grafos se comunican.

Huecos: ninguno nuevo en el motor para el diseño. Lo que no está medido es el orden exacto de entrega de eventos entre gestos concurrentes (`[?]`).

## 5. Pruebas previstas (TDD, en orden)
1. `GestureHost` crea su propio contexto y no comparte nodos con el `GraphHost` de vistas (D1).
2. Un envoltorio de gesto se añade con padre secundario y es válido mientras cualquiera de sus padres lo esté (D2).
3. `TapGesture` reconoce un toque y no reconoce un arrastre (composición mínima, D4).
4. `ExclusiveGesture` da prioridad al primero; `SimultaneousGesture` entrega a los dos (D4).
5. Destruir el `GestureHost` devuelve sus nodos y subgrafos a la base (D3).
6. Profundidad: 20.000 envoltorios de gesto sin recursión.

## 6. Preguntas abiertas (solo medir SwiftUI real)
- Orden de entrega de eventos entre gestos concurrentes.
- Cuándo se cancela un gesto que ya empezó (`[?]`).

## 7. Medidas de gestos contra SwiftUI real (2026-11-20, `parity/SwiftUIProbe/gesture-live.swift`, interacción manual)
Medido con eventos reales de ratón sobre una ventana activa, con el bucle de `NSApplication` (el bucle de `RunLoop` no entrega los eventos; ver el commit de la sonda).
- **Toque solo** (`onTapGesture`): un clic produce un `tap` (5 de 5 clics).
- **Arrastre solo** (`DragGesture(minimumDistance: 0)`): `changed` llega en ráfagas cada ~8 ms durante el movimiento y `ended` al soltar.
- **Toque y arrastre simultáneos** (`simultaneousGesture` con `DragGesture`): en un **clic sin movimiento**, `drag.ended` y después `tap` llegan con el mismo instante (orden: arrastre terminado, luego toque). En un **arrastre con movimiento**, `drag.ended` llega y **no hay toque**. El toque se cancela por el movimiento.
- **Límite**: el umbral de movimiento que cancela el toque no está medido; solo se sabe que un arrastre de unos 60 a 120 puntos lo cancela. Este dato confirma la forma de `TapRecognizer` (cancelado por movimiento), pero no fija el umbral de 10 puntos, que sigue siendo provisional.
- **Pendiente**: cancelación de un gesto ya empezado y orden entre gestos exclusivos (no medido en esta sesión).

## 8. Límites conocidos (cierre de C11)
- **Umbral del toque**: el movimiento que cancela el toque está entre 10 y 60 puntos. Sesgo conocido: 60 cancela (medido manualmente); 10 es provisional en `TapRecognizer`. No se pudo barrer con inyección: los eventos sintéticos no llegan a los reconocedores de SwiftUI en este entorno.
- **Cancelación de un gesto ya empezado** y **orden entre gestos exclusivos**: sin medir.
- **Gestos concretos** (`DragGesture`, `LongPressGesture`, `SequenceGesture`): van a SAGUI, no a SAGCore.
