---
name: anti-slop-pipeline
description: "Marco de trabajo y pipeline de verificación anti-AI-slop en 4 capas (cheapest-first) que orquesta reglas estáticas y de arquitectura, revisión IA con análisis de impacto fuera del diff, Property-Based Testing + Mutation Testing incremental, pruebas de integración reales, verificación adversarial y métricas empíricas. Usar cuando el usuario quiera montar un pipeline anti-slop, orquestar verificaciones por capas o adoptar rigor determinista sin frenar la velocidad."
metadata:
  added: "2026-12-02"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Pipeline de Verificación Anti-Slop (4 Capas *Cheapest-First*)

**Principio rector:** para mantener un alto volumen de generación con agentes sin caer en *AI slop*, **el costo de verificar debe ser tan barato y automatizado como el de generar**. En lugar de intentar leer código más rápido, el peso se mueve a un embudo determinista y adversarial que corre antes de que un humano abra el diff.

## Mapa del marco de trabajo

| Técnica anti-slop | Skill del toolkit | Rol en el pipeline |
|---|---|---|
| Estática, tipos estrictos y *Architectural Fitness Functions* | `architecture-fitness-functions` | Capa 1 (segundos) |
| Bloqueo de contratos/oráculos y generación adversarial | `adversarial-verification` | Transversal (verificación de lock en Capa 1 + falsificador) |
| Revisión IA e impacto en *callers* fuera del diff | `code-review` + procedimiento L2 | Capa 2 (30–60 s) |
| Auditoría UX, accesibilidad, resiliencia y microcopy en UI | `frontend-anti-slop-audit` | Transversal frontend (auditoría de PR / brownfield) |
| *Property-Based Testing* sobre invariantes | `property-based-testing` | Capa 3 (1–3 min) |
| *Mutation Testing* incremental sobre diff/dominio crítico | `mutation-testing` | Capa 3 (1–3 min) |
| Pruebas de integración reales (cero mocks por defecto) | `real-integration-testing` | Capa 4 (2–5 min) |
| Métricas empíricas y efecto trinquete (*ratchet*) | `verification-metrics` | Transversal (medición y retroalimentación) |

## Las 4 capas (*Cheapest-First*)

| Capa | Qué verifica | Skills / Herramientas | Velocidad típica |
|---|---|---|---|
| **1. Estática y Arquitectura** | Sintaxis, tipos estrictos, SAST, reglas custom de patrones, límites de capas, integridad de `.oracle-lock`. | `architecture-fitness-functions`, `adversarial-verification/scripts/oracle-lock.sh verify`, TypeScript strict, Semgrep, CodeQL, `dependency-cruiser`, `import-linter`, Ruff. | Segundos |
| **2. Revisión IA con Grafo** | Impacto en *callers* fuera del diff, errores semánticos, manejo silencioso de errores. | `code-review` + análisis de *callers* fuera del diff; opciones externas con grafo del repo: Greptile, CodeRabbit, Qodo. | 30–60 seg |
| **3. Rigor de Comportamiento** | Invariantes, casos borde y calidad real de las aserciones. | `property-based-testing` + `mutation-testing` incremental sobre el diff. | 1–3 min |
| **4. Runtime / Integración** | Comportamiento real contra DB, colas, contratos y servicios vecinos. | `real-integration-testing` (Testcontainers, `oasdiff`, Pact; sandboxes efímeros opcionales). | 2–5 min |

Ver comandos concretos por capa y stack en `references/layer-catalog.md` y una configuración base en `assets/verify-pipeline.conf.example`.

## Proceso (orden fijo)

En los bloques de comandos, sustituye el valor de `SKILL_DIR` por la ruta real de la carpeta que contiene este `SKILL.md` (ruta absoluta: `~` no se expande entre comillas). Cada bloque la define porque cada comando se ejecuta en un shell nuevo.

1. **Configurar `verify-pipeline.conf` en la raíz del proyecto.** Define cada check con formato `<capa> | <nombre> | <comando>` (capas `1` a `4`), partiendo de `assets/verify-pipeline.conf.example`.
2. **Bucle de autocorrección del agente durante desarrollo.**
   - Tras cada edición significativa, el agente corre solo Capa 1:
     ```bash
     SKILL_DIR="/ruta/a/anti-slop-pipeline"  # carpeta que contiene este SKILL.md
     bash "$SKILL_DIR/scripts/verify-pipeline.sh" --max-layer 1
     ```
   - En cambios rutinarios, ejecuta Capa 1 al 100 % y muestreo estocástico auditable en capas ≥ 2 para evitar complacencia y ahorro de tiempo:
     ```bash
     SKILL_DIR="/ruta/a/anti-slop-pipeline"  # carpeta que contiene este SKILL.md
     bash "$SKILL_DIR/scripts/verify-pipeline.sh" --sample 50 --log .verify-history.tsv
     ```
   - En dominio crítico (`auth`, `pagos`, `permisos`, contratos públicos) y en CI de PR, corre el pipeline al 100 % sin muestreo:
     ```bash
     SKILL_DIR="/ruta/a/anti-slop-pipeline"  # carpeta que contiene este SKILL.md
     bash "$SKILL_DIR/scripts/verify-pipeline.sh" --log .verify-history.tsv
     ```
   - **Regla no negociable:** el agente nunca edita `verify-pipeline.conf`, baja umbrales ni modifica archivos bloqueados en `.oracle-lock` para obtener verde.
3. **Ejecutar análisis de impacto fuera del diff (Capa 2).** Cuando no hay una herramienta externa de grafo en CI:
   - Lista los símbolos públicos/exportados modificados en el diff (`git diff origin/main...HEAD`).
   - Busca todos sus *callers* fuera de los archivos del diff con `grep`/`rg`.
   - Revisa cada *caller* afectado buscando contratos rotos, manejo silencioso de errores o cambios de semántica usando `code-review`.
4. **Conectar puntos de ejecución.**
   - **Git `pre-commit`:** Capa 1 (`--max-layer 1`).
   - **Git `pre-push`:** Capas 1 a 3 (`--max-layer 3`).
   - **CI (Pull Request):** Capas 1 a 4 completas.
5. **Revisión humana enfocada al oráculo.** Una vez que el embudo pasa en verde, la revisión humana se concentra exclusivamente en dos preguntas:
   1. **¿Es este el cambio correcto de negocio?**
   2. **¿Los contratos y propiedades reflejan exactamente lo que se pidió?**
6. **Adoptar con efecto trinquete (*ratchet*).** No montes las 4 capas de golpe en un repo heredado; sigue el plan progresivo de la semana 1 en `references/adoption-ratchet.md`.

## Plantilla de salida

```markdown
# Reporte de pipeline anti-slop: [rama o PR]

- **Configuración**: `[ruta a verify-pipeline.conf]`
- **Resultado global**: [OK | FALLA en capa N]

## Resumen por capa
| Capa | Checks ejecutados | Estado | Duración |
|---|---:|---|---:|
| L1 Estática y Arquitectura | [N] | [PASS/FAIL] | [Ns] |
| L2 Revisión IA / Callers fuera del diff | [N] | [PASS/FAIL/SKIP] | [Ns] |
| L3 PBT + Mutación incremental | [N] | [PASS/FAIL/SKIP] | [Ns] |
| L4 Integración real | [N] | [PASS/FAIL/SKIP] | [Ns] |

## Fallos bloqueantes (si aplica)
- `[capa / check]`: [resumen del error y acción correctiva]

## Preguntas para revisión humana
- [ ] ¿Es este el cambio correcto de negocio?
- [ ] ¿Los contratos y propiedades reflejan lo solicitado?
```

## Rutas de scripts

`verify-pipeline.sh` exporta `SKILLS_DIR`, la carpeta que contiene este skill y sus vecinos, para que `verify-pipeline.conf` llame a sus scripts sin rutas fijas: `bash "$SKILLS_DIR/mutation-testing/scripts/mutation-scope.sh"`. Si los skills están en otro sitio (por ejemplo, en CI), define `SKILLS_DIR` antes de ejecutarlo. Si un script no existe, su check falla.

## Mutación según la herramienta

`mutation-scope.sh --run` acota al diff con Stryker, Maven y cargo-mutants. mutmut y Gradle no aceptan ese alcance por línea de comandos y el script sale con 2 si hay cambios. Para ellos, `assets/verify-pipeline.conf.example` trae una alternativa: `mutmut-gate.py`, que exige un score mínimo sobre las estadísticas de mutmut, o PITest con `mutationThreshold`. Deja activa una sola línea.

## Muestreo estocástico anti-complacencia (Ley de Goodhart)

Si el agente implementador conoce de antemano exactamente qué checks fijos se ejecutarán, tiende a optimizar solo para pasar esas comprobaciones en lugar de asegurar el dominio. Para romper la complacencia sin perder determinismo:

- **Capa 1 nunca se muestrea:** tipos, límites de capas, Semgrep y `.oracle-lock` corren siempre al 100 % (cuestan segundos y protegen la arquitectura base).
- **Muestreo auditable en capas ≥ 2 (`--sample` + `--seed`):** en corridas locales rutinarias, `verify-pipeline.sh --sample 50` selecciona al azar al menos un check por capa ≥ 2 e imprime `SEED: <valor>` para que cualquier fallo sorpresa sea 100 % reproducible con `--sample 50 --seed <valor>`.
- **Oráculos *holdout*:** ejecuta auditorías adversariales o suites de muestreo *después* de que el implementador declare "listo", sin exponer esos tests durante la implementación.
- **Exhaustividad obligatoria:** cambios en dominio crítico y CI de PR corren al 100 % sin `--sample`.
