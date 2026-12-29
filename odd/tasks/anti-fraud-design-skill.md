# Skill `anti-fraud-design` (sistemas de cara a un público abierto)

Objetivo: crear en `dev-ai-toolkit` un skill portable para diseñar, revisar o endurecer controles antifraude en productos abiertos al público, con referencias progresivas y evals de activación/calidad.
Rama: `feat/anti-fraud-design` · Validador: `skill_lint.py`, `toolkit.py`, `eval_kit.py`, tests shell.

## Specs

- **S1 — Activación:** doble condición (superficie pública/autoservicio + decisión sobre abuso de un efecto de negocio); excluir seguridad genérica, UI, tests, costos, documentación, KYC legal, incidentes retrospectivos y controles internos aislados (viáticos, nómina, gastos, compras internas).
- **S2 — Procedimiento:** 10 fases (delimitar, mapear decisiones, invariantes, barreras de datos, confianza progresiva, prevención por superficie, detección/respuesta, offline/custodia, verificación adversarial, dictamen GO/NO-GO); formato de reporte exacto y variante de diseño breve; recuperación de errores; límites y ética para público abierto.
- **S3 — Referencias:** 7 archivos de carga progresiva (`data-barriers.md`, `public-trust.md`, `abuse-surfaces.md`, `payments-and-payouts.md`, `review-and-redress.md`, `offline-custody.md`, `verification.md`), portables y sin dependencia de GLP-OS.
- **S4 — Evals:** `triggers.yaml` con positivos/negativos bilingües difíciles (incluye KYC legal, incidentes, PR de UI, tests, procesos internos); `prompts.md` con escenarios sintéticos realistas (4 problemas + golden positivo con mutaciones + contradicción PENDIENTE + fuera de alcance).
- **S5 — Verificación e integración:** `skill_lint --strict` sin avisos; `toolkit.py validate` sin errores; `eval_kit.py validate --strict`; `bash -n install.sh`; tests `tests/*_test.sh`; auto-disparo real con OpenCode; README/CHANGELOG/CATALOG actualizados; commit en rama `feat/anti-fraud-design`.

## Tasks

| ID | Specs | Estado |
|---|---|---|
| T1 | S1-S3 | hecho (SKILL.md + 7 references) |
| T2 | S4 | hecho (triggers.yaml + prompts.md + 2 runs de activación) |
| T3 | S5 | hecho (validadores, auto-disparo y commit) |

## Log

- **L1 (2026-12-28):** el propietario pide guardar el aprendizaje antifraude como skill en `dev-ai-toolkit`, orientado a sistemas de cara a un público abierto, con apoyo de Astra y créditos fuera del presupuesto de GLP-OS.
- **Diseño:** 3 sesiones Astra High (blueprint, abuso público, pagos/payouts) + 1 revisión adversarial; veredicto APTO CON CAMBIOS (0 BLOCKER, 5 HIGH, 7 MEDIUM, 1 LOW, 1 NIT). Se aplicaron H1-H5, M1-M7, L1 y N1.
- **Evidencia de activación:** OpenCode `2026-12-28-201446`: must 14/14; must-not 13/16 (1 falso positivo N8 y 2 timeouts). Ajuste de descripción/límites para excluir controles internos aislados. Repetición must-not `2026-12-28-202623`: 15/16 correctos, 0 falsos positivos, 1 timeout (N7; ya había pasado en la primera corrida). Queda pendiente ablación con/sin skill y corrida con más repeticiones.
- **Pendiente (auditoría 2026-12-28, M11):** repetir los 14 positivos con la descripción final y registrar al menos un escenario de trabajo.
