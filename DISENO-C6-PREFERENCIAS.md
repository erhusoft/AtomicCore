# Diseño C6: preferencias y puente entre contextos

Estado: diseño, sin código. Fuentes [O] medidas por desensamblado (no ejecutado): `NativeAttributeGraphBackendProbe/core/SWIFTUICORE_FASE6_PREFERENCIAS.md` (binario SwiftUICore 6890D0C7, macOS 15.8) y `core/SWIFTUICORE_LECTURA_CALLBACK_INVALIDACION.md` (AttributeGraph, misma caché). `[?]` = no medido. Las firmas públicas siguen el estilo de C3–C5 (`@_spi(Host) public` para lo que cruza el paquete).

## 1. Alcance
- Dentro: claves de preferencia por vista, combinación en orden de hijos, puente `PreferenceBridge` entre la vista y el host, corte por semilla en el host y corte por igualdad en `onPreferenceChange`.
- Fuera (C7 y posteriores): layout, display list, animación y gestos. La integración completa con `ViewGraph` se decide en C10; aquí solo se define la pieza de SAGCore.
- El callback de invalidación entre contextos, que `ESTADO.md` dejó para C6, entra aquí solo en la forma que necesita el puente (ver §4).

## 2. Qué mide Apple [O]
1. Cada vista exporta por clave un `Attribute<Key.Value>` en `PreferencesOutputs`. El padre combina a sus hijos con `PreferenceCombiner<Key>`, que guarda `[WeakAttribute<Key.Value>]` y lo recorre en orden de array con `GetWeakValue` (opciones 0).
2. Un hijo cuyo débil ya no resuelve se omite. El primer hijo vivo fija el acumulador y los siguientes se combinan con `PreferenceKey.reduce(value:nextValue:)`. `[?]` qué hace exactamente la rama nula cuando todos los hijos son nulos.
3. El host recibe el resultado por `PreferenceBridge` + `HostPreferencesCombiner`. Añadir o quitar un hijo no pasa por el grafo de dependencias: muta el cuerpo de la regla (`AGGraphMutateAttribute(invalidating=1)`, 12/12 sitios) y avisa al host con `GraphHost.graphInvalidation(from:)`, que encola una transacción vacía.
4. El corte a nivel de host es por `VersionSeed` (`GraphHost.updatePreferences()` compara la semilla del valor con la última guardada), no por igualdad de valor.
5. `onPreferenceChange` corta por `Equatable ==` y encola la acción con `Update.enqueueAction`.
6. Las lecturas de este tramo son todas con opciones 0. Los débiles se usan para listas de hijos, no para estado.
7. El callback de invalidación de AttributeGraph solo se dispara entre contextos del mismo grafo (`AGGraphCreateShared`), cuando el consumidor de otro contexto tiene una entrada cruzada y ha habido una lectura desde el último aviso. No se dispara para `@State` local. Corrige F2 §2.3.

## 3. Decisiones
- **D1. Clave de preferencia**: `PreferenceKey` con `reduce` y `defaultValue`, como en C5 (`EnvironmentKey`). `PreferenceKeys` es un conjunto ordenado de tipos de clave (`PreferenceKey.Type`), con `==` por contenido.
- **D2. Combinador**: `PreferenceCombiner<Key>` guarda `[WeakAttribute<Key.Value>]` (no `Attribute`), recorre el array en orden y omite los débiles nulos. Mantiene la regla de Apple (§2.2). `[?]` si el orden del array es el de los hijos en la vista.
- **D3. Puente al host**: `PreferenceBridge` mantiene un `HostPreferencesCombiner` con mutación del cuerpo más `graphInvalidation`, igual que Apple (§2.3). No se añade una arista de dependencia para añadir o quitar hijos.
- **D4. Corte en el host**: `GraphHost.updatePreferences()` compara la semilla de `PreferenceValues` con la última guardada. Si cambió, avisa. La semilla se combina con `merge32` en el escritor (§2.4).
- **D5. Corte en `onPreferenceChange`**: `Value: Equatable` y `==` antes de encolar la acción (§2.5). Sin `Equatable`, no compila (firma de Apple).
- **D6. Callback entre contextos**: el puente registra el callback de invalidación en el contexto del host, no en el local. Se implementa solo si hay al menos dos hosts (contextos) compartiendo grafo; en un solo host no se llama. Condiciones medidas (§2.7): consumidor limpio, entrada de otro contexto, salidas ≥ 1, y lectura desde el último aviso.

## 4. Lo que el motor debe ofrecer
Ya disponible en `master` [O por la auditoría y el código]: `WeakAttribute` (lectura con `value(of:)` dentro de regla), `mutateBody(of:as:invalidating:)`, `makeMap`, `makeRule`, contexto compartido y callback de invalidación entre contextos (`88ddc05`).

Cubierto por escenarios del oráculo que ya pasan (135/135 en debug y release, ejecución `d0dbc6c`, salida en `native-results-b655237/out`):
- Lectura de débil tras invalidar el subgrafo del hijo, dentro de una regla que se re-evalúa: `weak-read-after-child-invalidate`.
- Varios débiles sobre el mismo hijo: `weak-multiple-on-same-child`.
- Combinador de tres hijos con invalidación del central: `weak-combiner-three-children-invalidate-middle`.
- Débil leído dentro de una regla y fuera de una regla: `weak-attribute-in-rule`, `weak-attribute-outside-rule`.

No es un asunto del motor: el corte por semilla frente a `==` en `updatePreferences` es política de SwiftUI (`VersionSeed`), no de AttributeGraph. Se mide en SAGCore con sus propias pruebas, no con el oráculo.

Conclusión: no hace falta añadir escenarios nuevos antes de implementar C6. La versión anterior de esta sección decía lo contrario por no haber comprobado la lista de escenarios.

## 5. Preguntas abiertas (solo midiendo contra SwiftUI real)
- ¿Cuántos combinadores se re-evalúan cuando cambia la preferencia de una hoja bajo N niveles de `VStack`?
- ¿Qué hace la rama nula de `PreferenceCombiner.value` cuando todos los hijos son nulos?
- ¿`updatePreferences` devuelve `true` solo por cambio de semilla aunque el valor sea igual?
- ¿`overlayPreferenceValue` y `backgroundPreferenceValue` añaden un ciclo de actualización extra?

## 6. Pruebas previstas (TDD, en orden)
1. `PreferenceKeys` (conjunto ordenado, `==` por contenido) y `PreferenceKey.reduce`.
2. `PreferenceCombiner` con débiles: orden de array, omisión de nulos, primer hijo como acumulador.
3. `PreferenceBridge` con mutación del cuerpo + `graphInvalidation`, sin aristas nuevas.
4. Corte por semilla en `updatePreferences` y corte por `==` en `onPreferenceChange`.
5. Callback entre contextos: solo con dos hosts y lectura previa.
6. Profundidad: árbol de hijos de al menos 20.000 niveles sin recursión.
