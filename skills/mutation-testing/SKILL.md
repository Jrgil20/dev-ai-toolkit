---
name: mutation-testing
description: "Verificación de calidad real de tests mediante mutation testing incremental sobre el diff o el dominio crítico (Stryker, mutmut, PIT, cargo-mutants) para eliminar la ilusión del code coverage y detectar AI slop. Usar cuando el usuario pida mejorar la calidad de aserciones, medir mutation score, ejecutar pruebas de mutación, auditar tests generados por IA con alta cobertura pero baja verificación, o integrar la capa 3 del pipeline anti-slop."
metadata:
  added: "2026-12-02"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Mutation Testing

La cobertura de código (*code coverage*) solo mide **ejecución**; el *mutation testing* mide **verificación**. Los agentes de IA alcanzan con facilidad coberturas superiores al 90 % escribiendo tests que espejan la implementación o contienen aserciones débiles que siempre pasan. Inyectar fallos deliberados (cambiar `>` por `>=`, invertir condiciones, eliminar llamadas) expone qué brechas de validación existen realmente.

## Fórmula de Mutation Score

```text
detectados = Killed + Timeout
total_evaluables = detectados + Survived + NoCoverage
mutation_score = (detectados / total_evaluables) * 100
```

Los estados `CompileError`, `RuntimeError`, `Ignored` y `Pending` no se cuentan como mutantes sobrevivientes.

## Proceso (orden fijo)

1. **Acotar el alcance.** Nunca ejecutes mutación sobre todo el repositorio en desarrollo diario. Limita la corrida al diff contra la rama base o al dominio crítico (pagos, cálculos, permisos, reglas de negocio) usando `--include <regex>`.
2. **Detectar herramienta y preparar el comando.** Ejecuta `scripts/mutation-scope.sh` para obtener los archivos de producción modificados (excluyendo archivos de test) y el comando exacto para el stack del proyecto:
   ```bash
   bash "$SKILL_DIR/scripts/mutation-scope.sh --base origin/main
   bash "$SKILL_DIR/scripts/mutation-scope.sh --include 'pagos|auth|permisos' --run
   ```
3. **Extraer reporte de sobrevivientes.** Si la herramienta genera un reporte JSON en el esquema estándar `mutation-testing-elements` (como StrykerJS), procesa el archivo con `scripts/survivors-report.py`:
   ```bash
   python3 skills/mutation-testing/scripts/survivors-report.py reports/mutation/mutation.json --min-score 80
   ```
4. **Entregar los sobrevivientes al agente como entrada.** Pasa la tabla de sobrevivientes y el bloque de instrucciones al agente implementador con dos restricciones no negociables:
   - Escribir o fortalecer tests que maten los mutantes listados verificando comportamiento del contrato.
   - **No modificar código de producción** para hacer desaparecer un mutante, salvo que el análisis confirme un bug real de negocio (en cuyo caso se documenta aparte).
5. **Gestionar mutantes equivalentes.** Si una mutación produce un programa semánticamente idéntico (ningún test puede distinguirla porque el comportamiento observable no cambia):
   - Documenta brevemente por qué es equivalente en el comentario de exclusión (ej. `// Stryker disable next-line <Mutator>: <motivo>`).
   - Nunca debilites ni elimines aserciones existentes para silenciar ruido.
6. **Aplicar umbrales y efecto trinquete (*ratchet*).**
   - Objetivo en lógica de dominio crítico: **> 80 %** de *mutation score*.
   - Fija un umbral bloqueante (`thresholds.break` en Stryker o `--min-score` en el script) igual o ligeramente inferior a la línea base actual, y súbelo cada vez que el módulo mejore. Nunca bajes el umbral para pasar CI.

## Herramientas por ecosistema

| Ecosistema | Herramienta | Alcance incremental / por archivo | Reporte típico |
|---|---|---|---|
| JS / TS | **StrykerJS** (`@stryker-mutator/core`) | `stryker run --incremental --mutate "src/a.ts,src/b.ts"` (admite rangos `archivo:inicio-fin`) | `reports/mutation/mutation.json` (JSON reporter) |
| .NET / Scala | **Stryker.NET** / **Stryker4s** | Equivalente en el ecosistema Stryker (`mutation-testing-elements`) | Reporte JSON / HTML de Stryker |
| Python | **mutmut** (v3+) | Configurar `[tool.mutmut]` con `paths_to_mutate = [...]` (o `source_paths = [...]`) en `pyproject.toml` y correr `mutmut run` | `mutmut results` / `mutmut show <id>` |
| Java / JVM | **PIT (PITest)** | Maven: `mvn test-compile org.pitest:pitest-maven:mutationCoverage -DtargetClasses=...` (o `<targetClasses>` en `pom.xml`). Gradle (`info.solidsoft.pitest`): configurar `targetClasses` en `build.gradle(.kts)` y ejecutar `./gradlew pitest` | `target/pit-reports/` o `build/reports/pitest/` |
| Rust | **cargo-mutants** | `cargo mutants --in-diff <archivo.diff>` | `mutants.out/` |

### Ejemplo mínimo de umbrales en StrykerJS (`stryker.config.json`)

```json
{
  "incremental": true,
  "reporters": ["clear-text", "json", "html"],
  "jsonReporter": { "fileName": "reports/mutation/mutation.json" },
  "thresholds": { "high": 80, "low": 60, "break": 75 }
}
```

## Cuándo combinar con otros skills

- Usa `property-based-testing` cuando sobrevivan múltiples mutantes aritméticos o de límites: una sola propiedad suele matar decenas de mutantes de golpe.
- Usa `adversarial-verification` para que un agente en contexto limpio escriba los tests que matan los mutantes sin heredar las suposiciones del implementador.
- Registra el *mutation score* en `verification-metrics` y compáralo contra el *code coverage* (brecha alta = señal de *AI slop*).
- Conecta la ejecución incremental en la **Capa 3** de `anti-slop-pipeline` y coordina la priorización general con `test-strategy`.

## Plantilla de salida

```markdown
# Reporte de mutación: [módulo o rama]

- **Herramienta**: [StrykerJS | mutmut | PIT | cargo-mutants]
- **Alcance**: [diff contra <ref> / filtro <regex>] ([N] archivos)
- **Mutation Score**: [XX.X%] (objetivo: >80% en dominio crítico)
- **Conteo**: Killed: [N] | Timeout: [N] | Survived: [N] | NoCoverage: [N] | Ignored: [N]

## Mutantes sobrevivientes y sin cobertura
| Archivo:Línea | Mutador | Reemplazo | Estado | Acción |
|---|---|---|---|---|
| `src/billing.ts:42` | EqualityOperator | `>=` | Survived | Agregar test en límite exacto |

## Mutantes equivalentes justificados
- `archivo:línea` — [razón técnica por la que el comportamiento observable no cambia]

## Siguiente paso
- [ ] Tests agregados para matar sobrevivientes sin editar producción
- [ ] Umbral trinquete actualizado si el score subió
```

## Rutas de scripts

En los ejemplos, `SKILL_DIR` es la carpeta donde está instalado este skill (por ejemplo `~/.claude/skills/<nombre>` o `skills/<nombre>` en este repo).
