# Plantillas de documentación fundacional

Usa estas seis plantillas sin cambiar sus títulos ni el orden de sus secciones. Sustituye cada indicación entre corchetes; elimina las instrucciones editoriales antes de entregar los documentos. Registra como supuesto cualquier dato que el usuario no haya confirmado.

## `docs/00-vision.md`

# Visión del proyecto: [nombre]

## Resumen
[Descripción breve del producto y de su propósito.]

## Problema
[Problema concreto, a quién afecta y cómo se resuelve actualmente.]

## Propuesta de valor
[Qué mejora ofrece el proyecto y para qué usuarios.]

## Objetivos
- [Resultado observable que se busca.]

## Actores
| Actor | Necesidad o responsabilidad |
|---|---|
| [Actor] | [Necesidad o responsabilidad] |

## Criterios de éxito
| Criterio | Métrica o evidencia |
|---|---|
| [Resultado esperado] | [Cómo se comprobará] |

## Supuestos
- [Supuesto pendiente de confirmar, o «Ninguno».]

## `docs/01-alcance.md`

# Alcance del MVP: [nombre]

## Incluido (IN)
- [Capacidad que forma parte de la primera versión.]

## Excluido (OUT)
| Capacidad | Motivo |
|---|---|
| [Capacidad fuera del MVP] | [Motivo] |

## Ideas futuras
- [Idea que podría evaluarse después del MVP.]

## Criterio de corte
[Regla para decidir si una petición pertenece al MVP.]

## `docs/02-requisitos-funcionales.md`

# Requisitos funcionales: [nombre]

Cada requisito debe ser verificable, tener prioridad MoSCoW y pertenecer a exactamente una feature. No reutilices IDs retirados.

## Requisitos

### RF-001 — [nombre breve]
- **Requisito:** El sistema debe [acción observable].
- **Actor:** [actor]
- **Prioridad:** [Must / Should / Could / Won't]
- **Feature:** [F-XX]
- **Criterios de aceptación:**
  1. [Condición verificable]
  2. [Condición verificable, si aplica]
- **Estado:** [Propuesto / Confirmado / Retirado]

## `docs/03-requisitos-no-funcionales.md`

# Requisitos no funcionales: [nombre]

Incluye solo categorías pertinentes. Toda afirmación de calidad debe tener una métrica comprobable; si la cifra es una propuesta, márcala como supuesto.

## Requisitos

### RNF-001 — [categoría y nombre breve]
- **Categoría:** [rendimiento / seguridad / disponibilidad / accesibilidad / privacidad / otra]
- **Requisito:** [Comportamiento o nivel de calidad verificable]
- **Métrica y umbral:** [valor, unidad y condiciones de medición]
- **Verificación:** [prueba, medición o evidencia]
- **Supuesto:** [Sí/No; explica si aplica]

## `docs/04-features.md`

# Features: [nombre]

Cada feature agrupa uno o más requisitos funcionales. Comprueba que cada RF aparezca aquí exactamente una vez.

## F-01 — [nombre]
- **Descripción:** [capacidad que recibe el usuario]
- **Corte del MVP:** [incluida / excluida y motivo]
- **Requisitos asociados:** [RF-001, RF-002]
- **Verificación:** [cómo comprobar que la feature está completa]

## Trazabilidad
| Requisito | Feature | ¿Incluido en el MVP? |
|---|---|---|
| RF-001 | F-01 | [Sí/No] |

## `docs/05-stack-sugerido.md`

# Stack sugerido: [nombre]

La recomendación es una propuesta, no una decisión cerrada. Vincula cada elección con restricciones o requisitos ya documentados.

## Restricciones consideradas
- [Plataforma, presupuesto, experiencia, plazo u otra restricción confirmada.]

## Recomendación
| Área | Tecnología sugerida | Justificación |
|---|---|---|
| [frontend / backend / datos / despliegue] | [opción] | [Vínculo con requisitos o restricciones] |

## Alternativa
| Área | Tecnología alternativa | Ventaja y costo de cambio |
|---|---|---|
| [área] | [opción] | [ventaja y desventaja] |

## Riesgos y decisiones pendientes
- [Riesgo o decisión por validar.]

## Siguiente paso
[Acción recomendada después de validar esta documentación.]
