---
name: autonomy-tiers
description: "Clasificación determinista de tareas por riesgo (L0–L9) y perfil operativo (P0–P3), con contrato de evidencia, revisión y carril de modelo free-first, más un bucle de aprendizaje sobre ledger. Usar cuando el usuario pregunte qué tier, autonomía o revisión necesita una tarea; cómo repartir modelos y cuotas entre proyectos; o cómo convertir rechazos de revisión en gates."
metadata:
  added: "2026-12-09"
  updated: "2026-12-09"
  review-by: "2027-06-09"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Autonomía por tiers y carriles

Convierte una tarea o proyecto en un contrato verificable: tier de riesgo, perfil operativo, evidencia exigida, revisión humana, autonomía y carril de modelo. La salida es determinista; el agente no elige "por feeling".

## Procedimiento

1. **Recolectar contexto.** Piso del proyecto, 4 ejes (reversibilidad, alcance, datos, exposición), verificabilidad (oráculo completo/parcial/solo juicio) y efectos de la sesión. Si falta un dato, no adivines (ver Recuperación).
2. **Calcular el tier.** `tier_efectivo = max(piso, max(ejes), declarado, composición)`; un metadato incierto fuerza L5. Consulta `references/placement-rubric.md`.
3. **Derivar el perfil.** P0 L0–L2, P1 L3–L4, P2 L5–L6, P3 L7–L9; aplica el techo de verificabilidad (solo juicio → mínimo P2). Consulta `references/tier-matrix.md`.
4. **Asignar carril free-first.** Maker gratis en P0–P1; DeepSeek revisa P1 en lote; P2 usa maker pagado y checker de otra familia; P3 human-only. Consulta `references/lanes-and-quotas.md`.
5. **Emitir el contrato.** Usa la plantilla de salida. Incluye los ejes que fijaron el tier, la evidencia, la revisión, la autonomía y el carril.
6. **Registrar y aprender.** Escribe la fila del ledger (sin prompts ni secretos) y aplica la autoridad: fast-down inmediato, slow-up con histéresis. Consulta `references/learning-loop.md`.

## Reglas duras

- P0/P1 nunca usan `agy`; el premium se habilita por planificación P2 o verificación P2/P3.
- El checker siempre es de familia distinta al maker. Si el maker es DeepSeek-free, el checker no puede ser DeepSeek.
- Cuota agotada = `waiting_on_quota`; nunca se escala de carril automáticamente.
- DeepSeek y modelos sin ZDR quedan bloqueados en ≥L7; P3 es human-only con artefactos redactados.
- Sin oráculo no hay autonomía desatendida, aunque el tier sea bajo.
- La autoridad no sube por tiempo: solo por tareas limpias en el ledger.
- La revisión humana es de **decisión y evidencia**, no de código; si el riesgo no se puede evaluar sin ser experto, la tarea se bloquea.
- SubQ Savant es **especialista en contexto y primera revisión**, no maker universal; timeout + reintento + fallback.

## Qué revisa el humano (no es el código)

El paquete debe responder en lenguaje llano:

1. ¿Qué cambia para el usuario o el sistema?
2. ¿Cómo sé que funciona? (comando, salida, hash)
3. ¿Qué puede salir mal y cómo se revierte?
4. ¿Qué quedó sin verificar?
5. ¿Qué decisión se pide?

| Perfil | Objeto de revisión |
|---|---|
| P0 | nada |
| P1 | excepción/veto; resumen de 3 líneas + evidencia |
| P2 | paquete de 5 respuestas + reporte adversarial; diff opcional |
| P3 | plan, flujo de datos, impacto, rollback y SHA; código solo con experto |

- **P2-light:** auto-aceptar con veto 24 h si ≤N líneas, sin superficie sensible, gates verdes y falsificador sin bloqueantes.
- **L8–L9 sin experto:** parkear o pedir auditoría externa; no aprobar a ciegas.

## Plantilla de salida

```text
Tarea: <id>
Tier: L<N> (ejes: <eje=Lx, ...>; composición: <score>)
Perfil: P<0-3>
Evidencia: <gates y recibos>
Revisión: <ninguna | veto 24h | paquete X min | aprobación por acto>
Autonomía: <rama/commit/PR/deploy>
Maker: <modelo> · Checker: <modelo o gates>
Autoridad: <0-3> · Triggers: <si aplica>
```

## Recuperación de errores

- Metadato faltante o contradictorio: asigna L5, marca `clasificacion_humana_requerida` y pide el dato; no ejecutes.
- Checker de la misma familia: cambia a uno de otra familia; si no hay, detén la tarea.
- Cuota agotada: estaciona en `waiting_on_quota` hasta `resets_at + 30s`; no promociones el carril.
- Maker free falla 2 puertas o 2 intentos: sube a DeepSeek pagado; nunca directo a premium.
- Discrepancia entre tier declarado y composición: gana el más restrictivo y registra el evento.

## Cuándo no usar

- No usar para revisar un diff o un PR: eso es `code-review` o `anti-slop-pipeline`.
- No usar para elegir hosting, precios o deploy: eso es `deployment-cost-expert`.
- No sustituye las puertas específicas de testing, arquitectura o seguridad; las orquesta.
- Fuera de alcance: decidir el contenido técnico de una tarea o aprobar un riesgo que el humano no ha aceptado.

## Referencias

- `references/tier-matrix.md`: L0–L9, perfiles P0–P3 y puertas acumulativas.
- `references/placement-rubric.md`: ejes, fórmula, composición, autoridad y ejemplos.
- `references/lanes-and-quotas.md`: inventario real, free-first, maker-checker, ToS y cuotas.
- `references/learning-loop.md`: ledger, retro, promoción a gates y métricas.
