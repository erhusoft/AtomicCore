# DISENO-C12: registro de tipo de vista por atributo

Estado: diseño, sin implementar. Responde a `AGGraphGetAttributeInfo`, que en la tabla de nombres queda como
«descriptor interno, sin equivalente».

## 1. Problema

SwiftUI usa `AGAttribute.info` (`AGGraphGetAttributeInfo`) en 21 funciones distintas, una llamada cada una, en tres
familias (medido en `NativeAttributeGraphBackendProbe/core/ag_callsites.json`):

| Familia | Funciones | Para qué |
|---|---|---|
| Reflexión de vistas | `StaticBody`/`DynamicBody` (`metaProperties`, `value`, `buffer`); `ViewValuePredicate.apply`; `ViewStatePredicate.apply`; `ViewRendererHost.findIdentifier` | leer propiedades del struct de la vista (`@State`, `@Binding`), filtrar y buscar vistas por tipo e identificador |
| Texto | `RendererEffectDisplayList.scrapeContent`; `TextChildQuery.scrapeContent` | extraer el texto de las vistas (accesibilidad y búsqueda) |
| Ciclo de vida | `MatchedSharedFrame.willRemove`; `CallbacksPhase.willRemove` | reaccionar antes de eliminar un atributo |

Apple lo resuelve con el descriptor interno `AGAttributeType` (tipos, vtable, diseño). Imitarlo sería reproducir su ABI
interno, y no hace falta: el motor no necesita saber qué tipo de vista guarda un atributo. Lo necesita SAGCore.

## 2. Decisión propuesta

SAGCore guarda, junto a cada atributo de vista, un **registro tipado** del tipo de vista y de sus propiedades. El motor
no cambia.

- `ViewRecord`: el tipo de la vista (`Any.Type`), el atributo de su cuerpo (`AnyAttribute`) y una lista de propiedades
  leíbles (nombre y acceso tipado).
- El registro se crea en el mismo sitio donde SAGCore crea la vista (`GraphHost`, el subgrafo que la contiene). Muere con
  su subgrafo, igual que cualquier nodo (principio 2 de AGENTS.md).
- Reflexión sin ABI: las propiedades se enumeran con `Mirror` **de forma iterativa** (cola explícita, sin recursión; el
  test de profundidad de 20.000 niveles se aplica si la enumeración es anidada).

## 3. Lo que cubre cada familia

- **Reflexión:** `metaProperties` devuelve pares (nombre, atributo). `findIdentifier` recorre el árbol de registros desde
  una raíz, comparando tipo e identificador. Los predicados comparan `ViewRecord.type`.
- **Texto:** cada vista puede declarar su contenido de texto (`ScrapeableContent`); el recorrido es iterativo.
- **Ciclo de vida:** el subgrafo notifica antes de eliminar; `willRemove` se registra como observador del registro.

## 4. Lo que queda fuera

- No se reproduce `AGAttributeType` ni su vtable.
- No se reproduce el `body` como puntero crudo: SAGCore accede al cuerpo por su atributo y tipo declarados.
- No se mide el coste de la reflexión con `Mirror` hasta tener el registro; se mide en release antes de considerarlo
  terminado (regla 4 de AGENTS.md).

## 5. Pruebas previstas (TDD)

1. Un registro guarda el tipo y el atributo de la vista; un predicado de tipo lo encuentra y otro no.
2. `metaProperties` enumera las propiedades en orden de declaración y no incluye propiedades calculadas.
3. `findIdentifier` recorre desde una raíz, encuentra la vista y no se rompe con subárboles eliminados.
4. Destruir el subgrafo borra el registro (`nodeCount` vuelve a la base).
5. Enumeración profunda (20.000 niveles) sin recursión.
6. `willRemove` se llama una vez, antes de la eliminación.

## 6. Preguntas abiertas

- ¿Cómo se declaran las propiedades legibles? Opción A: `Mirror` automático sobre el struct. Opción B: un protocolo que la
  vista implementa. Recomendación: A para paridad con SwiftUI (sus propiedades `@State` son automáticas); B solo si A da
  problemas medidos.
- Medir antes de decidir: cuántas propiedades tienen las vistas de los controles básicos (Button, Toggle, Text).
