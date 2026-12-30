# AGENTS.md — dev-ai-toolkit

Base personal de skills portables (estándar Agent Skills) y subagentes para desarrollo.
Este repo es la única fuente de verdad; las herramientas consumen desde aquí vía `install.sh`.
Estructura y filosofía: `README.md`. Política de fechas y mantenimiento: `docs/maintenance.md`.

## Reglas

- `CATALOG.md` y `catalog/agents.yaml` son generados: nunca editarlos a mano. Regenerar con
  `python3 scripts/toolkit.py catalog` (también tras editar un agente o mover un submódulo).
- Skills propios (`skills/`, `standalone/`): el frontmatter lleva el bloque `metadata`
  (`added`, `updated`, `review-by`, `volatility`, `status`, `lang`, `origin`).
  Al cambiar contenido: `updated` = hoy y `review-by` según `volatility`
  (conceptual 12 meses · tooling 6 · pricing 3).
  Commits sin cambio de contenido llevan `[skip-date]` en el mensaje.
- `SKILL.md` de 500 líneas como máximo; checklists y material largo van en `references/`.
- Skill propio nuevo: `python3 scripts/skill_lint.py --skill <nombre> --strict` sin avisos y evals en
  `evals/<nombre>/` (≥3 casos que deben activarlo, ≥2 que no, ≥2 prompts reales) que pasen
  `python3 scripts/eval_kit.py validate --strict`.
- Fricción real de una herramienta o skill (flag que no existe, error silencioso, comando que sale 0
  con error): registrarla con `log-papercut` en `papercuts/<skill>/`, sin secretos ni rutas personales.
- Colaboraciones de quien usa el toolkit (error, mejora o PR): con el skill `toolkit-contribute` y las reglas de
  `CONTRIBUTING.md`. Se puede sugerir una vez; nunca se envía nada sin aprobar el texto exacto.
- La telemetría de uso (`python3 scripts/skill_usage.py`) guarda solo fecha, skill, disparo, agente y commit;
  nunca prompts ni contenido de archivos. No es fuente de verdad para `review-by`.
- `vendor/` se copia sin modificar (re-sync en `docs/maintenance.md` §4).
  `external/` son submódulos: no editar en el lugar.
- Cada script de un skill tiene su test en `tests/<nombre>_test.sh`: bash, sin red ni dependencias.
- Todo cambio lleva entrada en `CHANGELOG.md` (Keep a Changelog, fechas `YYYY-MM-DD`, en español).
- Idioma: la documentación humana (`README.md`, `CHANGELOG.md`, `docs/`) va en español neutro. Los
  skills existentes se quedan como están: no se traducen en masa. Los skills nuevos y las reescrituras
  mayores van en inglés (cuerpo y `references/`, con `metadata.lang: "en"`), pero su `description`
  conserva los términos disparadores en español. Detalle: `docs/skill-design-rules.md`, «Idioma de los skills».
- Commits en Conventional Commits; ramas `feat/…`, `fix/…`, `docs/…` con PR a `main`.
- Sin secretos, credenciales ni rutas personales en el repo.

## Gate de confirmación antes de ejecutar

Antes de ejecutar una tarea ambigua, costosa o con entregables, aplicar
[`docs/confirmation-gate.md`](docs/confirmation-gate.md). Regla corta: si una ambigüedad cambia
arquitectura, alcance, costo o resultado, se pregunta y se espera; no se construye, corre ni envía
nada derivado de una suposición.

## Verificación antes de dar algo por terminado

```bash
python3 scripts/toolkit.py validate   # 0 errores
python3 scripts/skill_lint.py         # 0 errores
python3 scripts/eval_kit.py validate --strict
python3 scripts/toolkit.py catalog --check
bash -n install.sh
fail=0; for t in tests/*_test.sh; do bash "$t" || { echo "FALLA: $t"; fail=1; }; done; [ "$fail" -eq 0 ]
```
