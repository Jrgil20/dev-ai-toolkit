# Skill quality tooling

Rama: `feat/skill-quality-tooling` · Entrega: `single-pr` (4 puntos pedidos juntos) · Runner: `bash tests/*_test.sh` + `python3 scripts/toolkit.py validate`

Herramientas deterministas para llevar al repo las prácticas del artículo de Uber sobre skills a escala: linter de diseño, evals mínimos, telemetría local de uso y reporte de fricción (*papercuts*). Tests y CI sin red ni modelos; el circuito 1 (`eval_kit.py run`) es manual y opt-in. Sin dependencias nuevas fuera de PyYAML.

## Specs

### S1 — Linter de diseño de skills

Nuevo `scripts/skill_lint.py`, independiente de `toolkit.py`. Escanea solo skills propios (`skills/`, `standalone/`); nunca `vendor/` ni `external/`.

Reglas:
- **R1 · disparadores**: la `description` contiene frases explícitas de activación (`Trigger:`, `Usar cuando`, `Use when`, `Activar`, `cuando el usuario`, `pide`, `delegar`). WARN si no.
- **R2 · recuperación de errores**: el cuerpo tiene una sección (heading) de error/fallo/recuperación/troubleshooting/`si algo falla`. WARN si no.
- **R3 · límites**: el cuerpo declara cuándo *no* usar el skill (`No usar`, `No activar`, `Excluir`, `Fuera de alcance`, `When not`, `Incompatible`, `No aplica`). WARN si no.
- **R4 · MCP embebido**: existe un `.mcp.json` dentro del skill. ERROR.

CLI: `python3 scripts/skill_lint.py [--root DIR] [--skill NAME] [--strict] [--json]`.
- Sin `--strict`: exit 0 salvo ERROR (R4); `--strict`: exit 1 también con WARN.
- `--root` permite apuntar a un árbol de fixtures en tests.
- Salida legible por skill/regla, resumen final (skills, ERROR, WARN, PASS) y exit 2 para uso inválido.
- `docs/skill-design-rules.md` explica cada regla, su origen (artículo de Uber) y cómo corregir; incluye los criterios que no se automatizan (un objetivo por paso, verificación por paso, comandos con resultado esperado).

Aceptación: `bash tests/skill_lint_test.sh` cubre PASS, cada WARN, R4, `--strict`, `--root`, `--skill`, `--json` y `-h`; el repo actual no produce ERROR.

### S2 — Evals mínimos por skill

Layout `evals/<skill>/`:
- `triggers.yaml`: `must_trigger` (≥3 frases reales que deben activar) y `must_not_trigger` (≥2 frases adyacentes que **no** deben activar), sin duplicados; `notes` opcional.
- `prompts.md`: ≥2 prompts reales con resultado esperado y campos de trayectoria.

Nuevo `scripts/eval_kit.py`:
- `validate [--root DIR] [--strict]`: estructura, conteos, skill existente en `skills/` o `standalone/`, duplicados, YAML válido. `_template` se ignora. Sin `--strict`, `prompts.md` ausente es WARN; con `--strict`, ERROR.
- `sheet SKILL [--root DIR]`: hoja de ejecución imprimible con casos numerados, columnas de registro (¿auto-disparó? trayectoria, resultado, notas), recordatorio de ablación (mismo prompt con y sin skill, comparación ciega) y guía de 70–90 % de acierto.
- `list [--root DIR]`: skills con evals.

Semilla: `evals/_template/` y `evals/code-review/` (casos redactados contra la `description` real de `skills/code-review`). Protocolo completo en `evals/README.md` (5 % golden, 80 % prompts reales, 15 % juicio del autor; ablación). Los tests y CI no llaman a modelos; `run` es el circuito manual opt-in.

**Registro:** `run` mide activación y escribe `evals/<skill>/runs/YYYY-MM-DD-HHMMSS.md` (sin sobrescribir). La trayectoria y la ablación se registran a mano con `sheet`, que imprime la hoja de ejecución.

**Circuito 1 — esta laptop.** Antes de CI o de cualquier entorno remoto, cada eval se corre en una sesión limpia del agente local (Claude Code/OpenCode) con los skills instalados por `install.sh`. La activación se registra automáticamente en `evals/<skill>/runs/YYYY-MM-DD-HHMMSS.md` con `eval_kit.py run`; la trayectoria y la ablación se registran a mano con `sheet`. El hook de `skill_usage.py` confirma el disparo real en sesiones normales. Los circuitos remotos (sandbox, CI) son posteriores: primero hay que descartar la dependencia del entorno del autor, como encontró Uber con sus devpods.

Aceptación: `bash tests/eval_kit_test.sh` cubre árbol válido, skill inexistente, conteos insuficientes, duplicados, YAML inválido, `--strict`, `_template` ignorado y `sheet`.

### S3 — Telemetría local de uso

Nuevo `scripts/skill_usage.py`, estado **fuera del repo**:
`$DEV_AI_TOOLKIT_STATE_DIR` → `$XDG_STATE_HOME/dev-ai-toolkit` → `~/.local/state/dev-ai-toolkit`, archivo `usage.jsonl`.

- `log --skill NAME [--trigger auto|manual] [--source NAME] [--from-hook]`: agrega `{ts, skill, trigger, source, commit}`. Valida nombre (`^[a-z0-9]+(-[a-z0-9]+)*$`).
- `--from-hook`: lee JSON por stdin y toma `tool_input.skill` (fallback `tool_input.name`, `skill`); si no hay skill, exit 0 sin escribir ni romper la sesión hook.
- `report [--days N] [--json] [--state-dir DIR]`: usos por skill, último uso, reparto auto/manual, total y lista de skills propios **sin uso** en el periodo (candidatos a retiro junto a `review-by`).
- Nunca registra prompts, rutas ni contenido de archivos.
- `docs/usage-telemetry.md`: snippet de hook `PostToolUse` (matcher `Skill`) para Claude Code, notas de otros agentes y garantía de privacidad.

Aceptación: `bash tests/skill_usage_test.sh` con `state-dir` temporal cubre log/report, `--json`, nombre inválido, hook válido, hook sin skill, JSON malformado y ausencia de contenido sensible.

### S4 — Papercuts

Nuevo skill propio `skills/log-papercut/` (siempre instalado por `install.sh` como cualquier skill de `skills/`):
- `SKILL.md` con pasos numerados y metadata (`added`/`updated`: 2026-12-02, `review-by`: 2027-06-02, `volatility`: tooling, `status`: active, `lang`: es, `origin`: own).
- `scripts/papercut.sh`: escribe `papercuts/<skill>/YYYY-MM-DD-HHMMSS-<slug>.md` en la raíz del repo (resuelta por `readlink -f`), sin sobrescribir; campos objetivo, esperado, ocurrido, workaround, fix propuesto, agente, estado `open`; `--dir` para tests.
- `references/report-format.md`: formato exacto y ejemplo.
- `papercuts/README.md`: loop de triage (agrupar por skill → triage → causa raíz → fix → eval → cierre) y regla de no incluir secretos.

Aceptación: `bash tests/papercut_test.sh` cubre creación, nombre de archivo, campos, slug, no sobrescritura, skill inválido y `--help`; `toolkit.py validate` sigue en 0 errores.

### S5 — Integración y puertas

- `README.md`: estructura, sección de calidad de skills (4 herramientas), fila en "Uso típico", pasos de "Agregar un skill propio" y comandos.
- `AGENTS.md`: reglas nuevas (skill nuevo pasa `skill_lint.py --strict` y trae evals; papercuts) y bloque de verificación ampliado.
- `CHANGELOG.md`: entrada única con las cuatro piezas.
- `CATALOG.md`: regenerado con `log-papercut`.
- `.github/workflows/skills-health.yml`: corre `skill_lint.py` (modo normal), `eval_kit.py validate` y los 4 tests nuevos.
- `docs/maintenance.md`: cadencia de lint/evals, retiro por desuso y loop de papercuts.

Aceptación: `python3 scripts/toolkit.py validate` 0 errores, `python3 scripts/toolkit.py catalog` sin diferencias inesperadas, workflow YAML válido y `bash -n install.sh`.

## Tasks

| ID | Spec | Ruta | Estado | Evidencia |
|---|---|---|---|---|
| T1 | S1 | delegada (writer A) | completada | `tests/skill_lint_test.sh` 45/45; `skill_lint.py` sobre 25 skills: 0 ERROR, 53 WARN (backlog) |
| T2 | S2 | delegada (writer B) | completada | `tests/eval_kit_test.sh` 97/97; `evals/code-review` + `evals/log-papercut` validados; circuito 1: code-review 9/12 must (75 %), log-papercut 3/3, must-not 6/6 |
| T3 | S3 | delegada (writer C) | completada | `tests/skill_usage_test.sh` 89/89; reporte local sin prompts |
| T4 | S4 | delegada (writer D) | completada | `tests/papercut_test.sh` 41/41; `skill_lint --skill log-papercut --strict` 0 WARN |
| T5 | S5 | inline (parent) | completada | README/AGENTS/CHANGELOG/maintenance/CI; `CATALOG.md` regenerado (51 elementos) |
| T6 | S1-S5 | inline (parent) + verificador | completada | verificador: 0 blockers; recheck focal sin blockers funcionales; flecos A1 y aviso por proyecto corregidos |

Risk: T1-T4 `none` (scripts y archivos nuevos, opt-in). T5 `item 5` (CI). El verificador independiente cubre el diff completo de T5 al final.

## Log

- L1 (2026-12-02, usuario, verbatim): «perfecto puedes crear un subagent para cada punto detectado? esto mejorara mucho al calida de este repositorio»
- L2 (2026-12-02, decisión del usuario): «Implementar los 4 puntos» — tooling real, no cuatro definiciones de agentes sin scripts detrás.
- L3 (2026-12-02, diseño): cada punto vive en un script/directorio propio para que los cuatro writers tengan superficies de edición disjuntas y corran en paralelo; el parent integra README/AGENTS/CHANGELOG/CATALOG/CI. Origen de las reglas: https://www.uber.com/us/en/blog/optimizing-ubers-agent-skills/
- L4 (2026-12-02, entorno): Engram no está disponible en esta sesión; el espejo `odd/skill-quality-tooling/tasks` queda pendiente.
- L5 (2026-12-02, usuario, verbatim): «recuerda que como primer circuito de evaluacion incluso tienes esta laptop» — el circuito 1 de S2 se ejecuta en esta máquina, en sesión limpia, antes de CI o entornos remotos.
- L6 (2026-12-02, evidencia del circuito 1): `opencode run -m opencode-go/deepseek-v4.1-flash --format json --archived` invocó `skill=code-review` con el prompt del diff de login y devolvió la plantilla esperada (veredicto ❌ + hallazgos 🔴). El runner parsea eventos `tool_use` con `part.tool == "skill"`.
- L7 (2026-12-02, primera corrida oficial): `eval_kit.py run code-review` dio 5/6 must y 4/4 must-not; una segunda pasada de `--case must` dio 4/6. Total 9/12 (75 %), dentro de la banda 70–90 %. Los misses son frases sin objeto en cwd vacío; con diff real el disparo fue consistente. Los dos reportes quedan en `evals/code-review/runs/`.
- L8 (2026-12-02, CATALOG): regenerado tras inicializar netlify/vercel; además de `log-papercut`, corrige las fechas `added` de 4 agentes (2026-07-01 real vs 2026-12-02 previo) y la fila de `security-audit`.
- L9 (2026-12-02, verificador): 0 blockers; S1-S5 cumplen. Advisories corregidas: contrato determinista vs circuito manual (A1/A2), `--skill`+`--from-hook` ahora mutuamente excluyentes (A3, exit 2), redacción de `--skill` en log-papercut (A4), precedencia de estado y campos de telemetría (A5). Además: `PAPERCUTS_ROOT` aísla efectos secundarios, aviso si el skill no está instalado y caso D3 autocontenido. Circuito log-papercut post-install: 3/3 must.
