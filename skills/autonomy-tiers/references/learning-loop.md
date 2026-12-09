# Bucle de aprendizaje

## 0. Paquete de evidencia (lo que revisa el humano)

El paquete se genera desde el harness y responde en lenguaje llano:

1. **Qué cambia** para el usuario o el sistema (outcome, no implementación).
2. **Cómo se sabe que funciona**: comando, salida real, hash del commit/artefacto.
3. **Qué puede salir mal** y cómo se revierte (radio de impacto + rollback).
4. **Qué quedó sin verificar** (dudas del falsificador y límites conocidos).
5. **Qué decisión se pide**: aprobar, rechazar o reducir alcance.

No se acepta como evidencia primaria el relato del agente ni un volcado de código. El diff es opcional: se abre solo si la evidencia es ambigua o el dominio exige experto. **P2-light:** veto 24 h si ≤N líneas, sin superficie sensible, gates verdes y falsificador sin bloqueantes. **L8–L9 sin experto:** parkear o auditoría externa; no aprobar a ciegas.

## 1. Ledger (JSONL append-only)

Una línea por tarea; la escribe el orquestador, nunca el modelo.

```json
{
  "ts": "2026-12-09T12:00:00Z",
  "project": "win-agent-node",
  "task_id": "local-001",
  "tier_assigned": "L5",
  "tier_effective": "L5",
  "profile": "P2",
  "implementer": "kimi-k3",
  "verifier": "gpt-6-luna",
  "gates": ["lint", "tests", "pbt", "mutation-diff"],
  "result": "accepted",
  "attempts": 1,
  "review_minutes": 8,
  "cost_source": "openusage",
  "failure_class": null,
  "composition_score": 12,
  "authority": 2,
  "reviewed_commit_sha": "…",
  "trace_ref": "store://…",
  "prev_hash": "…",
  "entry_hash": "…"
}
```

Reglas:

- `entry_hash = SHA-256(prev_hash + entrada)`; cadena verificable.
- Trazas completas en almacén separado; el ledger no guarda prompts, secretos ni rutas personales.
- Aprobaciones humanas ligadas al SHA exacto del commit revisado.

## 2. Retro (semanal o cada N tareas)

- Retrabajo por tier; escapes posteriores a la aceptación; escaladas tardías.
- Top clases de fallo; minutos de revisión por tarea aceptada; costo por tarea aceptada.
- Conversión de rechazos en gates; gates repetidos en ≥2 proyectos.
- **Métrica norte:** minutos de revisión por tarea aceptada planos mientras crece el volumen.

## 3. Rechazo convertido en gate

1. Rechazo con causa repetida → gate determinista en el proyecto (test, lint, Semgrep, PBT).
2. Gate repetido en ≥2 proyectos → candidato a `dev-ai-toolkit`.
3. Fallo de activación/procedimiento de un skill → eval nuevo; fricción de herramienta → papercut.
4. Tier mal calibrado → ajustar el eje o el piso del proyecto en la rúbrica, no el modelo.

## 4. Promoción al toolkit

- Patrón Uber Skill Workshop: 5% golden / 80% prompts reales / 15% juicio del autor + ablación.
- `SKILL.md` con frontmatter portable (AAIF) y cuerpo autocontenido; lo extenso va a `references/`.
- Papercuts con filtro de dos preguntas: reproducible en checkout limpio + corregible en el repo.
- Cada promoción entra como PR con eval y `review-by`.

## 5. Autoridad

- Inicio 2; máximo 3.
- Limpia: +1 cada 10 consecutivas (slow-up).
- Escape: -2 inmediato (fast-down).
- Techo: 3→P0, 2→P1, 1→P2, 0→P3.
- La histéresis evita oscilaciones; no se sube por tiempo.

## 6. Memoria

- Engram es *advisory*: recuperación *on-struggle*, nunca enforcement.
- Lo que debe cumplirse se compila en hooks, linters, tests o reglas de CI.
- TRACE/tellonce es la referencia para "corrección → hook"; sin Claude Code, se implementa el equivalente delgado para OpenCode.

## 7. Salud del loop

- La tasa de conversión de rechazos en gates debe subir.
- Los minutos de revisión por tarea aceptada deben mantenerse planos.
- El retrabajo por tier debe caer.
- Si la revisión crece con el volumen, el loop no está aprendiendo.
