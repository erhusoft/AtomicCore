# Diseño C7: layout

Estado: diseño, sin código. Fuente [O]: `NativeAttributeGraphBackendProbe/core/SWIFTUICORE_FASE7_LAYOUT.md` (binario SwiftUICore 6890D0C7, macOS 15.8, lectura de desensamblado, sin ejecutar SwiftUI). `[?]` = no medido. Firmas públicas al estilo de C3–C6 (`@_spi(Host) public` para lo que cruza el paquete).

## 1. Alcance
- Dentro: el atributo de layout por vista (`LayoutComputer`), la comparación por identidad, la caché de tamaño por propuesta exacta, el protocolo `Layout` mínimo con su caché, y la medición desde el exterior tras la actualización.
- Fuera: algoritmos concretos de stack/frame/padding (van en pasos posteriores), texto, animación (C9) y render (C10).

## 2. Qué mide Apple [O]
1. **La mayor parte del cálculo de layout no pasa por AG.** De 185 métodos de motor (`sizeThatFits`, `childGeometries`, `explicitAlignment`, `spacing`, `layoutPriority`), solo 17 llaman a AG. AG transporta un objeto `LayoutComputer` por vista; medir es una llamada Swift directa sobre ese objeto.
2. Cada vista de layout crea una regla con estado (`StatefulRule where Value == LayoutComputer`). Hay 151 sitios con tipos de cuerpo (hojas, unarias, inset, spacer, raíz).
3. **Corte por identidad**: `LayoutComputer.==` compara dos palabras (la referencia del motor y su generación). `updateIfNotEqual` decide con `Equatable.==` del motor si escribir la salida; si el motor es igual, no escribe.
4. **Caché de tamaño**: `ViewSizeCache` sobre `Cache3<ProposedViewSize, CGSize>`. La clave es la propuesta exacta (dos `Double?` con bandera de nil), sin redondeo ni cuantización. Vive en el motor, así que reemplazar el motor la invalida.
5. **Lector explícito**: `LayoutProxy.size(in:)` lee el `LayoutComputer` del hijo con `AGGraphGetInputValue(child, reader, options 0)` fuera de la actualización; la dependencia se registra contra el lector guardado en el proxy.
6. Medir un tamaño propuesto desde fuera ocurre tras la actualización del grafo, con `GetWeakValue` del `LayoutComputer` raíz (`SizeThatFitsMeasurer`, `ViewGraphGeometryObservers`).
7. Los offsets de campo (40 sitios) proyectan `ViewSize`/`CGPoint` (tamaños `0x10` y `0x20`) [?] en cuanto a qué campo exacto.

## 3. Decisiones
- **D1. Computar fuera del grafo**: el grafo solo transporta el objeto `LayoutComputer`; la medición y la colocación son llamadas Swift directas. Así el motor no ve propuestas, solo cambios del objeto.
- **D2. Identidad, no igualdad estructural**: `LayoutComputer` es un valor con identidad (`AnyObject` o caja con generación). Su `==` compara identidad y generación, igual que Apple (2 palabras). La regla con estado escribe salida solo cuando el motor cambia (`updateIfNotEqual`).
- **D3. Caché de tamaño por propuesta exacta**: `ViewSizeCache` guarda hasta 3 entradas (`Cache3`, [?] política de reemplazo) y compara la propuesta sin redondear. Se limpia al reemplazar el motor, no por transacción [?].
- **D4. Lector explícito**: `LayoutProxy` lee el hijo con un lector explícito y opciones 0 fuera de la regla. **Hueco del motor** (ver §4).
- **D5. Medición exterior**: `SizeThatFitsMeasurer` mide después de `updateOutputs`, leyendo el raíz con débil. **Hueco del motor**: lectura de débil fuera de regla (ver §4).
- **D6. Protocolo `Layout`**: `makeCache` y `updateCache` por vista, como `AnyLayout.Cache` en Apple. Sin caché global.

## 4. Lo que el motor debe ofrecer
Ya disponible en `master` [O por la auditoría y el código]: `makeRule` con estado (`StatefulRule`), `makeOffset`/offsets de campo, `mutateBody(of:as:invalidating:)`, `WeakAttribute`, `GetValue` con opciones 0.

Huecos (verificar antes de implementar):
- **H1. Lector explícito: RESUELTO**. El motor tiene `Graph.inputValue(of:for:)`, que registra la dependencia contra el lector explícito. Medido en el oráculo: `get-input-value-explicit-reader` (100/100 trazas iguales en debug y release) y `get-input-value-dup-prune` / `get-input-value-non-rule-reader` (102/102) [O, `docs/AUDITORIA-PARIDAD-MOTOR.md`].
- **H2. Débil fuera de regla: RESUELTO**. `WeakAttribute.value` fuera de una regla actualiza el objetivo si está sucio y devuelve el valor sin registrar dependencia [O, comentario en `Identity/WeakAttribute.swift`]. Medido en el oráculo: `weak-attribute-outside-rule` (en `SCENARIOS`). La medición exterior de `SizeThatFitsMeasurer` puede usar `value` directamente. La nota anterior de «solo dentro de una regla» era incorrecta.
- **H3. `WithUpdate` / `ClearUpdate`: APLAZADO a C10**. El motor tiene `setUpdate` / `clearUpdate` (usados por `GraphHost.inScope`), pero no `WithUpdate` de Apple. Solo lo usa el motor de medida de texto (10 sitios), que está fuera de C7. Se decide y se mide cuando se implemente el texto, en C10 [?].

Cada hueco se convierte en un escenario del oráculo (`NativeProbe`) antes de la implementación, según la regla de paridad.

## 5. Preguntas abiertas (solo midiendo contra SwiftUI real)
- ¿Cuántas entradas tiene `Cache3` y qué política de reemplazo usa?
- ¿La clave es la propuesta sin redondeo? (`0.1 + 0.2` frente a `0.3`)
- ¿`withMutableEngine` deja la identidad igual y AG no marca cambio? ¿Qué palabra distingue versiones?
- ¿Qué campo proyecta cada offset `(0, 0x20)`, `(0x20, 0x20)`, `(0x10, 0x10)`?
- ¿`GetInputValue` con lector explícito crea una arista permanente o temporal?
- ¿Cuántas llamadas a `sizeThatFits` por frame y cuántas aciertan la caché?

## 6. Pruebas previstas (TDD, en orden)
1. `LayoutComputer` por identidad y generación; `updateIfNotEqual` no escribe si el motor es igual.
2. `ViewSizeCache` con clave exacta: hit con la misma propuesta, miss con cualquier cambio (incluido `0.1 + 0.2`).
3. Reemplazo del motor limpia la caché; mutación en sitio no (según la medida de §5, a confirmar).
4. `LayoutProxy` lee el hijo con lector explícito (requiere H1 resuelto).
5. Medición exterior tras actualización (requiere H2 resuelto).
6. Profundidad: árbol de 20.000 hijos midiendo sin recursión.

## 7. Medidas contra SwiftUI real (2026-11-20, macOS, sonda en `SwiftAttributeGraph/parity/SwiftUIProbe`)
- **Prioridad de ajuste (`layoutPriority`)**: dos hijos `Color.clear.frame(minWidth: 10, idealWidth: 60)` dentro de un `HStack(spacing: 0)` de anchura fija. Con prioridad 0 para el primero y 1 para el segundo:
  | Anchura del contenedor | Hijo prioridad 0 | Hijo prioridad 1 |
  |---|---|---|
  | 80 | 10 | 70 |
  | 100 | 10 | 90 |
  | 120 | 10 | 110 |
  | 200 | 10 | 190 |
  Resultado: el hijo de menor prioridad se queda en su mínimo (10), y el de mayor prioridad recibe el resto, no un reparto igual. Esto contradice el reparto igual de `StackLayout` (que es un marcador provisional) y es la primera pieza que hay que implementar en la prioridad.
- **No medido todavía**: reglas de propuesta de marcos y la política de caché (`Cache3`, clave exacta con `0.1 + 0.2`). Quedan abiertas.
- **Propuesta que reciben los marcos** (sonda `parity/SwiftUIProbe/frames.swift`, host de 200×40; cada línea es lo que recibe el hijo, incluidas las sondas de mínimo y máximo que hace SwiftUI):
  | Modificador | Propuestas al hijo | Tamaño resultante del marco |
  |---|---|---|
  | `frame(width: 50)` | (50, 40), (50, 0), (50, ∞) | 50 × 10 |
  | `frame(maxWidth: 50)` | (50, 40), (0, 0), (50, ∞) | 10 × 10 |
  | `frame(minWidth: 50)` | (200, 40), (50, 0), (∞, ∞) | 50 × 10 |
  | `frame(height: 30)` | (200, 30), (0, 30), (∞, 30) | 10 × 30 |
  Lectura: un marco fijo fuerza su dimensión en la propuesta del hijo y deja pasar la otra; `maxWidth` y `minWidth` proponen el ideal como mínimo de su límite, y SwiftUI prueba siempre el mínimo `(0, 0)` o `(50, 0)` y el máximo `∞`. Esto sustituye la suposición de «propuesta igual» de `FrameLayout` y de la de `maxWidth` en C7.
- **Política de caché (`0.1 + 0.2`)**: no medida. La sonda no controla con precisión qué propuesta llega al `sizeThatFits` cuando se repite un tamaño, así que queda `[?]`.
- **Prioridad en el eje vertical** (`VStack`, misma sonda `parity/SwiftUIProbe/vertical.swift`): altura 80 → 10 y 70; altura 200 → 10 y 190. Igual que el horizontal. Iguales: 40/40 (80) y 100/100 (200). **Cerrado.**
- **Centrado en el eje transversal** (`HStack`, hijos de altura 20 y 6 en un contenedor de 20): el hijo de 6 queda en y = 7 = (20 − 6)/2. **Medido para el horizontal.** El vertical es la analogía y sigue sin medir.
- **Implementado** (commit 4a1f02d): prioridad en ambos ejes (`PrioritizedStack`, `StackAxis`); mínimo y máximo de `frame` (`FrameLayout.constrained`), que capan la propuesta del hijo y acotan el resultado.
- **Residual sin cerrar**: la política de la caché de tamaño (`Cache3`, clave exacta). La sonda no controla qué propuesta recibe la caché interna de SwiftUI al repetir medidas; medirla exige una herramienta distinta (no es una propuesta de layout). Queda documentada como límite, no como pendiente de implementación.
