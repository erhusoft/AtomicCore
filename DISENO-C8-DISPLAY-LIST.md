# Diseño C8: lista de dibujo (display list)

Estado: diseño, sin código. Fuente [O]: `NativeAttributeGraphBackendProbe/core/SWIFTUICORE_FASE8_DISPLAY_LIST.md` (binario SwiftUICore 6890D0C7, macOS 15.8, desensamblado, sin ejecutar SwiftUI). `[?]` = no medido. Firmas públicas al estilo de C3–C7.

## 1. Alcance
- Dentro: el ítem de la lista (`Item`: marco, versión, identidad, valor), la lista (`DisplayList`) con su igualdad, la versión y la semilla de contenido (`Version`, `Seed`), la traslación de la lista y el acceso a los atributos de la regla de ítem (`AnyInputsChanged` con exclusiones, débiles para la geometría).
- Fuera: rasterizado y caché de vistas de plataforma (`ViewUpdater`, `ViewCache`), renderizado asíncrono, archivado (`RBDisplayList`), animación de contenido (`InterpolatedDisplayList`, C9) y el host de render (C10).

## 2. Qué mide Apple [O]
1. **Ítem**: `Item = { frame (CGRect), version (Int), value (enum), identity (UInt32) }`, 0x48 bytes. **Igualdad: solo `identity` y `version`**; ni el marco ni el valor entran.
2. **Lista**: buffer de ítems más tres bytes de propiedades. **Igualdad**: mismo buffer, mismo número, e `identity`+`version` ítem a ítem.
3. **Versión**: contador global de proceso que se incrementa en cada ejecución de la regla (`Version(forUpdate:)`). `combine` toma el máximo.
4. **Semilla de contenido** (`Seed`, 16 bits): si la versión es 0, la semilla es 0; si no, `((v >> 16) * 33 ^ v) << 1 | 1` truncada a 16 bits. Siempre impar salvo 0. `invalidate()` pone `~s | 1` cuando la semilla no es 0.
5. **Traslación**: `translate(by:version:)` suma el desplazamiento al marco de cada ítem y pone su versión al máximo de la actual y la nueva.
6. **Corte de la regla de ítem**: `ShapeStyledDisplayList` llama a `AnyInputsChanged` excluyendo `position`, `containerPosition` y `view`. Si solo cambió la posición, la semilla de contenido se conserva. Si cambió algo del contenido (estilos, tamaño, entorno, transformación, insets), la semilla se recalcula. La versión se incrementa en cada ejecución de la regla.
7. **Geometría**: la regla de efecto de render crea 6 `WeakAttribute` por ejecución (argumentos de `GeometryProxy`), que se anulan al morir el subgrafo dueño [O].
8. **Modo de comparación** de las reglas de salida es `EquatableUnlessPOD` (modo 2), y `DisplayList` es `Equatable` con la igualdad de la punto 1-2 [O].

## 3. Decisiones
- **D1. Versión sin estado global**: Apple usa un contador global de proceso (`0x1ee145628`). No lo reproducimos: viola el principio de un hilo por grafo y el de no tener estado global sin dueño. La versión vive en el contexto del host (`GraphHost` o su `Data`), y se incrementa al ejecutarse cada regla de ítem. Esto difiere de Apple y se marca como decisión propia, no como paridad.
- **D2. Igualdad de ítem y lista**: igual que Apple, `identity + version` (no marco ni valor). Es grosero a propósito: un ítem nuevo nunca es igual al anterior, y el corte real está en no volver a ejecutar la regla, no en comparar la salida.
- **D3. Semilla**: la fórmula de Apple (punto 4), reproducida tal cual porque es aritmética pura y se verifica con tests. Sin `VersionSeed`/`merge32`: esos pertenecen a preferencias, no a la lista.
- **D4. Exclusiones de la regla**: usar `anyInputsChanged(excluding:)` del motor, que ya tiene oráculo medido (`any-inputs-changed`, `...-offset-edge`, `...-first-eval-before/after-read`).
- **D5. Geometría**: usar `WeakAttribute` para los argumentos del `GeometryProxy`, como Apple (6 por ejecución). Medido en el oráculo que un débil se anula al morir el subgrafo (`weak-read-after-child-invalidate`).
- **D6. Traslación**: iterativa sobre el buffer, sin recursión, con copia si el buffer no es único (copy-on-write).

## 4. Lo que el motor debe ofrecer
Ya disponible [O por la auditoría]: `anyInputsChanged(excluding:)`, `WeakAttribute`, `StatefulRule` con `SetOutputValue`, `EquatableUnlessPOD` (modo 2).

Huecos que no bloquean el diseño pero hay que anotar:
- **H1. `GetValue` con opciones `#4`** (lectura sin arista, identidad estable): medido en nativo, sin equivalente en SAG [O por auditoría]. Solo lo usa la identidad estable de `ForEach`; C8 no lo necesita si la identidad se pasa explícita.
- **H2. `GetCurrentAttribute` como dueño del `GeometryProxy`**: no encontrado en SAG por grep [?]. Se usa el atributo que crea la regla, así que no bloquea.
- **H3. `CurrentAttributeWasModified`**: sin equivalente [?]. Solo lo usa `Canvas`, que es C9 o posterior.

## 5. Preguntas abiertas (solo midiendo contra SwiftUI real)
1. ¿Con qué frecuencia la rama «solo se movió» (semilla conservada) frente a «cambió el contenido» durante una animación de posición?
2. ¿Qué atributos llegan exactamente en el array de exclusiones (`position`, `containerPosition`, `view`) y cuántos en `Canvas` (6)?
3. ¿La salida de `ShapeStyled` se compara realmente con `DisplayList.==` en el corte de `SetOutputValue`, y qué ve el consumidor con versión nueva y semilla igual?
4. ¿El contador global es realmente global entre grafos e hilos, o lo protege el hilo de render?
5. ¿Cuántos atributos débiles y `CreateOffsetAttribute2` produce una vista simple (`Rectangle().fill(.red)`, `Text`)?

## 6. Pruebas previstas (TDD, en orden)
1. `DisplayListItem`: igualdad solo por `identity` y `version`; un marco distinto con la misma identidad y versión es igual.
2. `DisplayList`: igualdad por buffer, número e identidad+versión ítem a ítem; `combine` toma el máximo de versiones.
3. `Seed`: fórmula exacta (0 → 0; un valor de prueba fijo → su semilla impar); `invalidate` aplica `~s | 1` solo si la semilla no es 0.
4. Versión por host: cada ejecución de una regla de ítem incrementa la versión del host; dos hosts no comparten contador (D1).
5. `translate`: suma el desplazamiento y pone la versión al máximo; copia el buffer si no es único.
6. Profundidad: traslación de una lista de 20.000 ítems sin recursión.
7. Exclusiones: cambio solo de `position` no cambia la semilla de contenido; cambio de `styles` sí (con `anyInputsChanged(excluding:)`).

## 8. Supuestos provisionales de la regla de ítem (`DisplayListItemRule`)
- **Origen del marco**: se toma como posición más posición del contenedor. No está medido contra Apple; es una suposición de implementación `[?]`.
- **Payload**: la semilla de contenido se usa como marcador del contenido del ítem. El contenido real de SwiftUI no está modelado `[?]`.
- Ambos se corrigen cuando se mida el marco de un ítem y se modele el contenido.
