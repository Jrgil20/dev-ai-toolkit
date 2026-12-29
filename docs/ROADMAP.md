# Roadmap — `dev-ai-toolkit`

Plan de trabajo para cerrar los pendientes abiertos de evaluación y empaquetado del repositorio.

## Fase 1 — Licencia y base de medición
- [ ] Definir y añadir archivo `LICENSE` en la raíz del repositorio.
- [ ] Revisar `CATALOG.md` y `scripts/eval_kit.py` para fijar el esquema JSON de métricas antes de instrumentar.

## Fase 2 — Costo, tokens y eficiencia (Issue #18)
- [ ] Extraer métricas de uso (`input_tokens`, `output_tokens`, `thinking_tokens`, `cache_read_tokens`, latencia) de los runners soportados en `scripts/eval_kit.py`.
- [ ] Calcular overhead del catálogo y costo estimado por corrida.
- [ ] Guardar reportes comparables por commit/versión y añadir pruebas unitarias del parser de métricas.

## Fase 3 — Trayectoria, calidad y ablación en escenarios reales (Issue #19)
- [ ] Diseñar un conjunto mínimo de fixtures de proyectos reales (en lugar de `mktemp -d` vacíos) en `evals/`.
- [ ] Implementar evaluación de trayectoria (herramientas invocadas, pasos innecesarios, cumplimiento de criterios) y corridas de ablación (con skill vs sin skill).
- [ ] Integrar un smoke test de los evals en `.github/workflows/skills-health.yml` (sin depender de APIs externas en CI).
