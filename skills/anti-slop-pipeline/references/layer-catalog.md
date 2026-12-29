# Catálogo de herramientas y comandos por capa

Referencia para llenar `verify-pipeline.conf` según el stack del proyecto. `verify-pipeline.sh` define `SKILLS_DIR` (la carpeta que contiene los skills) para cada comando; fuera de él, defínela tú.

## Capa 1 — Estática, tipos, arquitectura y bloqueo de oráculo (segundos)

| Verificación | Comando típico |
|---|---|
| Integridad de oráculos bloqueados | `bash "$SKILLS_DIR/adversarial-verification/scripts/oracle-lock.sh" verify` |
| TypeScript estricto | `pnpm exec tsc --noEmit` |
| Límites de capas TS/JS | `pnpm exec depcruise --config .dependency-cruiser.cjs src` |
| Límites de capas Python | `lint-imports` |
| Linter y APIs prohibidas Python | `ruff check .` |
| Reglas custom de invariantes (Semgrep) | `semgrep --config .semgrep/ --error src/` |
| Verificación de reglas Semgrep | `semgrep --test .semgrep/` |

## Capa 2 — Revisión IA con contexto de grafo (30–60 s)

- **Procedimiento local (sin servicio externo):**
  1. Identificar símbolos exportados cambiados en el diff contra `origin/main`.
  2. Buscar sus *callers* fuera del diff con `git grep` o `rg`.
  3. Ejecutar revisión estructurada con el skill `code-review` (o el agente `code-reviewer`) incluyendo esos *callers*.
- **Opciones externas en PR:** Greptile, CodeRabbit o Qodo configurados como check del repositorio.

## Capa 3 — Rigor de comportamiento: PBT + Mutación incremental (1–3 min)

| Verificación | Comando típico |
|---|---|
| Property-Based Testing (TS) | `pnpm test -- --grep "property"` (fast-check) |
| Property-Based Testing (Python) | `pytest -m property` (Hypothesis) |
| Property-Based Testing (Rust) | `cargo test prop_` (proptest) |
| Mutación del diff (Stryker, Maven, cargo-mutants) | `bash "$SKILLS_DIR/mutation-testing/scripts/mutation-scope.sh" --base origin/main --run` |
| Mutación con mutmut (3.6 o posterior) | `rm -f mutants/mutmut-cicd-stats.json && mutmut run && mutmut export-cicd-stats && python3 "$SKILLS_DIR/anti-slop-pipeline/scripts/mutmut-gate.py" --min-score 80` |
| Mutación con Gradle (PITest) | `grep -Eqs '^[[:space:]]*mutationThreshold[^0-9]*[1-9]' build.gradle build.gradle.kts && ./gradlew pitest` |
| Umbral de sobrevivientes JSON (Stryker) | `python3 "$SKILLS_DIR/mutation-testing/scripts/survivors-report.py" reports/mutation/mutation.json --min-score 80` |
| Auditoría de sobre-mockeo en el diff | `bash "$SKILLS_DIR/real-integration-testing/scripts/mock-audit.sh" --base origin/main --strict` |

Notas sobre mutación:
- `mutation-scope.sh --run` sale con 2 en mutmut y Gradle cuando hay cambios, porque no aceptan el alcance por línea de comandos. Usa su fila propia: ambas analizan todo lo configurado (`source_paths`, `targetClasses`), así que limítalo al dominio crítico.
- Stryker solo falla por score si `thresholds.break` está configurado. PITest, solo con `mutationThreshold`: por eso la fila de Gradle comprueba antes que exista y sea mayor que 0. Si se define en otro archivo (convention plugin, submódulo), ajusta la ruta del `grep`.

## Capa 4 — Runtime e integración real (2–5 min)

| Verificación | Comando típico |
|---|---|
| Integración real con Testcontainers (TS) | `pnpm test:integration` |
| Integración real con Testcontainers (Python) | `pytest -m integration` |
| Integración real con Testcontainers (Java/Go) | `mvn verify` / `go test -tags=integration ./...` |
| Cambios incompatibles en OpenAPI | `oasdiff breaking base-openapi.yaml head-openapi.yaml --fail-on ERR` |
| Contratos consumer-driven | Verificación Pact en CI del proveedor |
