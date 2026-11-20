# Diseño C9: animación (gestos fuera: van a SAGUI)

Estado: diseño, sin código. Fuentes [O]: `NativeAttributeGraphBackendProbe/core/SWIFTUICORE_FASE9_ANIMACION_GESTOS.md` (desensamblado de SwiftUICore, macOS 15.8, sin ejecutar SwiftUI), `SWIFTUICORE_FASE8_DISPLAY_LIST.md` (§2.2, `InterpolatedDisplayList`). `[?]` = no medido.

## 1. Alcance
- Dentro: la transacción que lleva la animación, el estado de una animación (`AnimatorState`), el atributo animado (`AnimatableAttribute`), y la lectura de la transacción sin crear arista.
- Fuera de C9: gestos (`DragGesture`, `TapGesture`, `GestureState`, `onChanged`/`onEnded`). Están en el framework `SwiftUI`, no en `SwiftUICore`; van a SAGUI, según acordamos.
- Fuera de C9 también: el contenido de transiciones (`ContentTransition`, `InterpolatedDisplayList`) y el grupo interpolador de la lista; se tratan después, cuando C10 tenga el render.

## 2. Qué mide Apple [O]
1. **La animación entra por la transacción**, no por una llamada directa del grafo. `withAnimation` llama a `withTransaction`; el host ejecuta `runTransaction`, que avanza `transactionSeed`. La transacción lleva el campo `animation: Animation?`.
2. **`AnimatableAttribute.updateValue`** es una regla con estado: lee el valor de origen con `GetValue` (opciones 0), lee la transacción **sin crear arista** (`ClearUpdate` y `SetUpdate` alrededor de la lectura), y llama a `AnimatorState.init` o `.update`.
3. **`AnimatorState`** no llama al grafo: es una máquina de estados sobre el valor, la animación y el instante. Avanza con `update(_:at:environment:)` y devuelve si siguió animando.
4. **Curvas**: `SpringAnimation.animate`, `FluidSpringAnimation.animate`, `DelayAnimation` (símbolos [O]). Las fórmulas exactas no están medidas aquí `[?]`.
5. **Corte**: la regla no escribe la salida si el valor animado es igual al anterior (`GetOutputValue` antes de `SetOutputValue`) [O por la estructura de `updateValue`].

## 3. Decisiones
- **D1. Transacción sin arista**: la regla lee la transacción con `clearUpdate`/`setUpdate` alrededor de la lectura, como Apple. Esto ya está medido en SAG (`clear-set-update`, `clear-set-update-nested-reverse`, 96/96).
- **D2. Estado de animación en el cuerpo de la regla**: `AnimatorState` vive en la regla con estado (`StatefulRule`), no en un global. Así cada animación tiene dueño y muere con su subgrafo (principio 2).
- **D3. Tiempo desde el host**: el instante llega como atributo de entrada del host, no de un reloj del proceso. El motor no lee el reloj del sistema.
- **D4. Sin animación = salto**: si la transacción no tiene animación, el valor cambia en el mismo ciclo, sin estado intermedio.
- **D5. Curvas**: se implementan primero las curvas lineal y de duración fija, que son deterministas y se pueden probar. Los resortes (`Spring`, `FluidSpring`) quedan como `[?]` hasta medirlos.

## 4. Lo que el motor debe ofrecer
Ya disponible [O por la auditoría y el código]: `clearUpdate`/`setUpdate` (medido), `StatefulRule` con `SetOutputValue`/`GetOutputValue`, `WeakAttribute`, `Equatable` sobre salidas.

Pendiente de confirmar: nada bloquea C9 en el motor. El único hueco de C9 es el significado del bit `0x2` de `GetValue` (ver fase 9, §4) `[?]`, y no se usa en el diseño.

## 5. Preguntas abiertas (solo midiendo SwiftUI real)
- Forma exacta de la curva de un resorte y de `FluidSpring` (constantes, tiempo de asentamiento).
- Cuándo termina una animación: umbral de diferencia o tiempo fijo.
- Si una transacción nueva a mitad de animación reinicia desde el valor actual o desde el origen.
- Cuántas veces se re-evalúa `AnimatableAttribute.updateValue` durante una animación de 1 segundo.

## 6. Pruebas previstas (TDD, en orden)
1. Transacción sin animación: el valor salta en el mismo ciclo, sin estado intermedio (D4).
2. Lectura de la transacción sin arista: cambiar la transacción no re-ejecuta la regla si el valor de origen no cambió (D1).
3. Animación lineal de duración fija: en la mitad del tiempo el valor es la media (D5).
4. Al terminar el tiempo, la regla deja de pedir actualizaciones y el valor final es el destino.
5. Dos animaciones en el mismo grafo no comparten estado (D2).
6. Profundidad: 20.000 animaciones independientes sin recursión.

## 7. Medidas contra SwiftUI real (2026-11-20, `parity/SwiftUIProbe/animation2.swift`, macOS)
Método: `AnimatableModifier` que recibe el valor interpolado en cada fotograma. `onGeometryChange` no sirve para esto: no ve los fotogramas intermedios de una animación.
- **Animación lineal de un segundo (0 → 100)**: lineal y de un segundo. 10 % cada 0,12 s, con 100 alcanzado en 1,02 s desde el primer fotograma. **Coincide con `AnimatableValueRule` (paso 3).**
- **Reinicio a mitad (0 → 100 a t=0, cambio a 200 a t≈0,5 s, valor 46 en ese momento)**: **no es lineal y no coincide con nuestra regla.** Entre muestras, la velocidad baja de unas 220 unidades/s (justo después del cambio) a unas 100 unidades/s (hacia el final). Llega a 200 en 1,50 s, es decir, unos 1,0 s después del reinicio. La duración se reinicia, pero la forma de la curva no es una interpolación lineal desde el valor actual.
- **Consecuencia**: el paso 3 sirve para la animación desde reposo. El reinicio con transacción nueva necesita una regla propia (probablemente conservar la velocidad, como en las animaciones interrumpibles de Apple), y eso queda como pendiente de implementar y de medir con más puntos.
- **Detalle del reinicio (medido con el instante exacto del cambio, dos ejecuciones casi iguales)**: antes del cambio la velocidad es unas 100 unidades/s. En el cambio salta a unas 249/s y decae hacia 100/s con una constante de tiempo de unos 0,5 s (el exceso sobre 100/s cae de 149 a 52 en 0,48 s; en el punto medio del decaimiento el exceso es de unos 103 en lugar de unos 92 de un decaimiento exacto, así que el ajuste es aproximado). Después la velocidad se mantiene en unas 100/s hasta llegar a 200.
- **Lectura**: el reinicio conserva la velocidad de la animación interrumpida y la reabsorbe con un decaimiento. Esto no es lo que hace la regla de C9 (interpolación lineal desde el valor actual). Implementar la forma exacta requiere medir más reinicios (distintos instantes y destinos) para ajustar el modelo; hasta entonces no se implementa.
- **Hipótesis probada: resorte críticamente amortiguado con velocidad inicial** (`parity/SwiftUIProbe/restarts.swift`, ajuste en memoria). Resultados por caso (error medio en puntos de valor; ω en 1/s):
  - 0,5 s → 200: error 1,3; ω 0,85; v0 270.
  - 0,2 s → 200: error 0,7; ω 0,65; v0 300.
  - 0,8 s → 200: error 3,2; ω 0,65; v0 190.
  - 0,5 s → 0: error 5,8; ω 3,3; v0 180.
- **Conclusión parcial**: para reinicios hacia arriba el resorte describe bien la curva (la regla lineal da un error de 17,7 en el caso 0,5 → 200). No se confirma un modelo único: ω y v0 varían entre casos, la velocidad inicial ajustada no es la velocidad previa de 100/s, y el caso hacia abajo no encaja. **No implementado**: hace falta medir más reinicios, sobre todo hacia abajo, antes de fijar la regla.
- **Ajuste sobre la rejilla completa del oráculo** (`parity/SwiftUIProbe/out/oracle-run-1.txt`, 20 reinicios: tiempos 0,1 a 0,9 s; destinos 200, 100, 0 y −100). Modelo: resorte críticamente amortiguado con velocidad inicial libre, ajustado por caso.
  - Destinos 100 y 200: error entre 0,04 y 2,8; ω entre 0,3 y 0,95; v0 entre 105 y 315.
  - Destinos 0 y −100: error entre 4 y 14; ω llega al tope de la rejilla (2,75). **El modelo no describe los reinicios hacia abajo.**
  - Conclusión: el resorte no es un modelo único. Con los datos actuales no se puede fijar la regla de reinicio; hace falta otro mecanismo o un modelo con dirección, y eso requiere más medidas hacia abajo.
- **Modelo con dirección distinta (probado y descartado)**: rejilla más amplia de rigidez (0,2 a 8) para los reinicios hacia abajo. El error sigue entre 4 y 10 (0 → 4 a 6; −100 → 8 a 10), y los parámetros no son estables entre tiempos. Un resorte con parámetros por caso no describe la bajada. Hace falta otro mecanismo (por ejemplo, un límite de velocidad o un tratamiento distinto del sobreimpulso), que no está medido.
- **Estado del oráculo propio**: `OracleAnimationTests` (no commiteado) compara la regla con los 21 escenarios: 15 fallan (todos los reinicios salvo los hacia 100), 6 pasan.
- **Oráculo ampliado a 36 escenarios** (destinos 200, 100, 50, 20, 0, −50, −100; tiempos 0,1 a 0,9 s; más la lineal). El runner ya compara muestras por tiempo más cercano, porque el número de fotogramas varía entre ejecuciones.
- **Ajuste del resorte en los reinicios hacia abajo**: el error crece con la distancia entre el valor actual y el destino (50: 1,9 a 3,8; 20: 3,1 a 4,9; 0: 4,0 a 5,9; −50: 6,2 a 8,1; −100: 8,3 a 10,3). La rigidez ajustada sube con el tiempo de reinicio (en el destino 50, de 2,0 a 4,0), y la velocidad inicial se queda cerca de 180. Hipótesis a probar: la rigidez se elige para llegar al destino exactamente a 1 s desde el reinicio (el tiempo de llegada medido es 0,99 a 1,00 s en todos los casos).
- **Constantes del resorte (leídas del binario, `__TEXT.__const`, con `ipsw dyld dump`)**: `SpringAnimation.animate` (`0x1e7637184`) carga `0,001` (umbral para dar la animación por terminada) y `2π` (`6,283185…`, y su negativo). Es el patrón de un resorte definido por periodo y amortiguamiento, no por rigidez directa. **Pendiente**: confirmar qué función usa la regla lineal interrumpida (si reenvía a un resorte de transición) y leer las constantes de la rama de reinicio.
- **Cadena de llamadas (desensamblado)**: `AnimatorState.update` (`0x1e771a5dc`) llama a `Animation.animate(value:time:context:)`, que despacha según la animación concreta. Entre ellas hay `UnitCurveAnimation`, `BezierAnimation`, `SpringAnimation`, `FluidSpringAnimation`, `DelayAnimation` y **`VelocityTrackingAnimation`** (`0x1e79ef5d4`). Esta última usa `VelocitySampler` y `VelocityState` (guardados en `AnimationContext`) y después llama a una animación base. **Hipótesis**: es el mecanismo que conserva la velocidad en el reinicio. **Pendiente**: cómo estima la velocidad el muestreador (extrapolación o promedio) y qué animación base se usa al reiniciar.
- **Muestreador de velocidad (parcial)**: `VelocitySampler` tiene `addSample(_:time:)`, `velocity` (devuelve `_Velocity`), `lastTime`, `isEmpty` y `reset()`. Las funciones de `addSample` y `velocity` son genéricas y llaman a helpers (`0x1e76a4178`, `0x1e76a38e0`, `0x1e76a4078`); la fórmula de estimación aún no está extraída. **Pendiente**: seguir esos helpers para ver si la velocidad es una diferencia entre las dos últimas muestras, un promedio o una extrapolación.
- **Helpers del muestreador (resultado)**: `0x1e76a38e0` y `0x1e76a4078` son accesores de `animatableData` de `_Velocity`, sin aritmética propia. La estimación de velocidad no está en ellos.
- **Pieza clave encontrada**: `SpringAnimation.init(mass:stiffness:damping:initialVelocity:)` (`0x1e7637000`) recibe la velocidad inicial como `_Velocity<Double>`. Es el mecanismo de conservación de velocidad en el reinicio: un resorte con masa, rigidez, amortiguamiento y velocidad inicial. **Pendiente**: encontrar quién construye ese resorte durante el reinicio (no hay llamada directa a `0x1e7637000`; probablemente vía witness o un alias) y los valores de masa, rigidez y amortiguamiento que usa. También `_Velocity.magnitudeSquared` (`0x1e76a4050`).
- **Constructores relacionados (símbolos)**: `SpringAnimation.init(mass:stiffness:damping:)`, `SpringAnimation.init(mass:stiffness:damping:initialVelocity:)`, `FluidSpringAnimation.init(response:dampingFraction:blendDuration:)`, `Spring.settlingDuration(target:initialVelocity:epsilon:)` y `AnimationPath.SpringElement.init(spring:from:to:initialVelocity:end:)`. **Vínculo**: `settlingDuration` usa un `epsilon` que es el mismo `0,001` que carga la función del resorte, así que la duración de llegada se calcula con esa constante. **Pendiente**: el constructor concreto del reinicio y sus parámetros de masa, rigidez y amortiguamiento.
- **Búsqueda del constructor del reinicio (sin resultado)**: las dos llamadas directas a `AnimationPath.SpringElement.init` (`0x1e78439cc`, desde el cierre de `KeyframeTrack.resolve`) y a `Spring.settlingDuration` (`0x1e732edf0`, desde `Text.Effect.DrawingStateAttribute`) **no son el reinicio de una animación lineal**. El resorte de reinicio se crea por una ruta indirecta (despacho genérico de `VelocityTrackingAnimation` hacia la animación base), que no se resuelve con búsqueda estática de llamadas en el tiempo previsto. Siguiente paso posible: trazar esa ruta en ejecución (no en el desensamblado), o aceptar el modelo medido sin derivar sus constantes.
- **Velocidad de arranque del reinicio frente a la velocidad previa** (oráculo ampliado con duraciones 0,5 s y 2 s; `parity/SwiftUIProbe`, 39 líneas): la velocidad en los primeros 80 ms tras el reinicio es entre 2,2 y 3,0 veces la velocidad previa en todos los casos (0,5 s: 200 → 520; 1 s: 100 → 217–298 según el instante; 2 s: 50 → 131–144). **Lectura**: la velocidad de arranque depende de la velocidad interrumpida (apoya la conservación de velocidad), pero el factor no es 1; no se explica con un reenvío directo de la velocidad. Sin resolver: qué estimador o qué ganancia usa el muestreador.
