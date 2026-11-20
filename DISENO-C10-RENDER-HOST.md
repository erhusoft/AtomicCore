# Diseño C10: host de render abstracto y cierre de SAGCore

Estado: diseño, sin código. Fuentes [O]: `NativeAttributeGraphBackendProbe/core/SWIFTUICORE_FASE2_CICLO_GRAPHHOST.md` (§3.1 bucle de render, §2.3 transacciones, `updateOutputsAsync`) y `DISENO-FRONTERA-CORE-UI.md` (fila C10: «¿se puede probar el core entero sin plataforma?»). `[?]` = no medido.

## 1. Alcance
- Dentro: el protocolo abstracto de host de render (`ViewRendererHost`), el bucle de render sin plataforma (`render(interval:updateDisplayList:targetTimestamp:)`), la actualización del grafo y de las salidas, un host headless para probar el núcleo entero, y el equivalente de `WithUpdate` (H3 aplazado desde C7).
- Fuera: render real, asíncrono (`updateOutputsAsync`, `WithMainThreadHandler`), capa de plataforma (CALayer, rasterizado), y todo lo de SAGUI.

## 2. Qué mide Apple [O]
1. **Un solo punto de entrada de invalidación de propiedades**: `ViewRendererHost.invalidateProperties(_:mayDeferUpdate:)` es el único llamador de `GraphHost.setNeedsUpdate` (FASE2 §1).
2. **Bucle de render**: `render(interval:updateDisplayList:targetTimestamp:)` actualiza el grafo (`updateGraph`), actualiza las salidas y, si hace falta, la lista de dibujo (FASE2 §3.1).
3. **Salidas**: `updateOutputs(async:)` lee las salidas raíz con débiles antes de evaluar; el camino asíncrono usa `WithMainThreadHandler` (FASE2 §3.1-3.2). Lo asíncrono queda fuera de C10.
4. **Actualización con token**: `WithUpdate` y el token TLS de actualización no aparecen como API pública en el binario; la lógica interna usa `evaluatingNode`/`currentSubgraph` [?] (FASE2 tabla de cruces). En el motor, `clearUpdate`/`setUpdate` ya están medidos contra Apple (96/96).

## 3. Decisiones
- **D1. Host abstracto**: `ViewRenderer` (protocolo) con `invalidateProperties` y `render(interval:updateDisplayList:targetTimestamp:)`, sin tipos de plataforma. Así el núcleo se prueba entero sin UI.
- **D2. Host headless**: implementación de `ViewRenderer` que no dibuja; solo actualiza el grafo y guarda la última salida. Es lo que permite probar C1–C9 en conjunto, igual que `ImageRenderer` sirve para probar vistas sin ventana.
- **D3. `WithUpdate` = alcance del token**: se implementa como una función `withUpdate` que llama a `clearUpdate()` antes del bloque y `setUpdate(token)` después, igual que el patrón ya medido. No se intenta reproducir el token TLS de Apple, que no está medido [?].
- **D4. Sin asíncrono**: `updateOutputsAsync` y `WithMainThreadHandler` quedan fuera. El render del host es síncrono y determinista, que es lo que necesitan las pruebas.
- **D5. Dependencias del host**: el host recibe el tiempo y la transacción como entradas (como C5, C9), no del reloj del sistema.

## 4. Lo que el motor debe ofrecer
Ya disponible: `clearUpdate`/`setUpdate`, `setNeedsUpdate`, `asyncTransaction`/`flushTransactions` (C2a), contextos compartidos y callback de invalidación (C6). Nada bloquea C10.

## 5. Preguntas abiertas (solo medir SwiftUI real)
- Orden exacto de `updateGraph` frente a `updateOutputs` en un frame con transacción pendiente.
- Si `render` puede llamarse sin `targetTimestamp` (el valor por defecto de Apple).
- Qué pasa con las transacciones que llegan durante `render` (reintento en el mismo frame, ya medido en C2a [O]).

## 6. Pruebas previstas (TDD, en orden)
1. `ViewRenderer`: `invalidateProperties` marca el host como necesitado de actualización, sin hacer trabajo inmediato (D1).
2. `render` actualiza el grafo y devuelve la última salida del host headless (D2).
3. `withUpdate` no crea arista al leer dentro del bloque (D3, mismo criterio que C9 paso 2).
4. Una transacción durante `render` provoca un segundo paso en el mismo frame (ya medido en C2a, se reafirma).
5. Un host headless completo de punta a punta: vista raíz con una entrada, cambio de entrada, `render`, salida esperada.
6. Profundidad: un árbol de 20.000 vistas renderizado sin recursión.
