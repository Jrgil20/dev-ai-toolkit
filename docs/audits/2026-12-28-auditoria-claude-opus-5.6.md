# Auditoría integral de dev-ai-toolkit

| Dato | Valor |
|---|---|
| Fecha de la auditoría | 2026-12-28 |
| Modelo | Claude Opus 5.6, modo Standard de Perplexity Computer |
| Alcance | Rama `main`, commit `43ae1e6` (2026-12-28), árbol limpio |
| Modalidad | Solo lectura. Las pruebas se ejecutaron en copias temporales |

**Marcas.** `[V]`: verificado por ejecución o lectura directa. `[S]`: supuesto o inferencia. `[NO VERIFICADO]`: dato externo que no se pudo comprobar. Cuando el texto está verificado pero su efecto no, se indica.

## 1. Resumen ejecutivo

El repositorio está bien organizado y sus compuertas pasan: 0 errores de validación, 15 de 15 suites de tests en verde y `CATALOG.md` sincronizado. No encontré hallazgos críticos. `install.sh` es idempotente y no sobrescribe contenido existente.

El problema dominante es otro: **varias herramientas de verificación aprueban cuando no han verificado nada**. Ocurre en el escáner de seguridad, el control de datasets, el pipeline anti-slop, el bloqueo de oráculos, la auditoría de mocks y el alcance de mutación. Es lo más urgente, porque el propósito del kit es impedir esos falsos «listo».

Los tests en verde no lo contradicen: cubren los casos previstos, no estos.

| Severidad | Hallazgos |
|---|---:|
| Crítico | 0 |
| Alto | 9 |
| Medio | 34 |
| Bajo | 31 |

**Primero conviene corregir:** `recon_audit.sh` (H1, H2), los dos controles de QLoRA (H3, H4) y los gates con falso OK (H7, H8, M1-M4).

**`anti-fraud-design`:** pasa el linter estricto y cumple las reglas formales. Tiene dos contradicciones técnicas que conviene corregir (M9, M10), y su prueba de activación positiva es anterior a la descripción final (M11).

## 2. Hallazgos altos

| ID | Evidencia | Problema e impacto | Corrección |
|---|---|---|---|
| H1 `[V]` | `standalone/ai-first-security-auditor/scripts/recon_audit.sh:81` | `npm audit` corre dentro del proyecto auditado y obedece su `.npmrc`. Un repositorio hostil puede elegir el registry y recibir variables de entorno del auditor. Reproducido con un registry local, que recibió un token ficticio. Requiere `package.json`, lockfile y secretos exportados. | Copiar solo manifiesto y lockfile a un temporal, limpiar el entorno y fijar el registry oficial. Hacer opcional el paso con red. |
| H2 `[V]` | `recon_audit.sh:52`, `:74`, `:81` | Falsos «limpio»: no detecta `postgresql://usuario:clave@`, ni `using (true)` en minúsculas. Sin `npm` termina con «Recon scan complete» y código 0. | `postgres(ql)?://`, `-i` en SQL y contar el fallo de `npm` como control incompleto. |
| H3 `[V]` | `skills/qlora-fine-tuning-guardrails/assets/audit_dataset.py:53`, `:58`, `:60` | Aprueba el colapso que debe frenar: 990 respuestas «Listo compa.» y 10 variadas dan AUDIT PASSED, código 0. Las respuestas de menos de 3 palabras no se cuentan. | Medir todas las respuestas, exigir el mínimo sobre respuestas útiles y añadir un test. |
| H4 `[V]` | `skills/qlora-fine-tuning-guardrails/SKILL.md:130-132`; `assets/e2e_healthcheck.py:86` | Promete comprobar memoria, diversidad > 0.45 y > 15 tok/s. El script usa 0.35, no comprueba memoria y no aplica umbral de velocidad. | Implementar los tres controles o rebajar lo que promete el texto. |
| H5 `[V]` | `skills/qlora-fine-tuning-guardrails/SKILL.md:105` | Recomienda `llama-server --host 0.0.0.0` sin clave: expone el modelo a la red. Contradice `skills/inference-security-hardening/SKILL.md:115`. | Usar `127.0.0.1`; para acceso remoto, túnel o clave. |
| H6 `[V]` texto; no ejecutado | `skills/secure-ssh-tunnels/references/troubleshooting.md:44-45` | Si el puerto remoto lo usa «another service», indica `fuser -k 8082/tcp`: puede matar un servicio ajeno. | Identificar proceso y dueño; terminar solo un ssh propio o cambiar de puerto. |
| H7 `[V]` con stub; `[S]` con OpenCode real | `skills/opencode/scripts/opencode-run.sh:168-173` | Con `-w`, el `--gate` corre en `--dir` o en el directorio actual, no en el worktree. «gate PASSED» puede validar código sin cambios. | Ejecutar el gate en el worktree; mientras tanto, rechazar `-w` junto con `--gate`. |
| H8 `[V]` | `skills/mutation-testing/scripts/mutation-scope.sh:164`; `skills/real-integration-testing/scripts/mock-audit.sh:108` | Omiten archivos nuevos sin `git add` y salen con 0. Desde un subdirectorio, `mock-audit.sh --strict` no encuentra tests, y `mutation-scope.sh` calcula rutas erróneas. | Añadir `git ls-files --others --exclude-standard` y `git diff --relative`; probar ambos casos. |
| H9 `[V]` | `skills/clean-architecture/references/dependency-rules.md:11`, `:14` | El grep que «debe dar 0 resultados» no detecta `from sqlalchemy.orm import …` ni `from myapp.infrastructure…`. El agente `arch-auditor` se apoya en esta referencia. | Ampliar los patrones, presentarlo como heurística y remitir a `architecture-fitness-functions`. |

## 3. Hallazgos medios

### Gates y scripts

| ID | Evidencia | Problema e impacto | Corrección |
|---|---|---|---|
| M1 `[V]` | `skills/anti-slop-pipeline/scripts/verify-pipeline.sh:253`, `:270`, `:335` | «RESULTADO: OK», código 0, sin ejecutar ningún check (`--only-layer` de una capa vacía). | Fallar si se ejecutaron 0 checks. |
| M2 `[V]` | `verify-pipeline.sh:293`, `:296` | `false \| tee log` da PASS. Los conf del repositorio no usan tuberías. | `bash -o pipefail -c`. |
| M3 `[V]` | `skills/adversarial-verification/scripts/oracle-lock.sh:173-193`, `:232` | Un manifiesto vacío da «OK: 0 archivo(s)», código 0. | Exigir cabecera y al menos una entrada. |
| M4 `[V]` | `oracle-lock.sh:122`, `:218` | Ignora symlinks: añadir uno o cambiar su destino pasa `verify`. | Registrar o rechazar symlinks. |
| M5 `[V]` | `mutation-scope.sh:172`, `:241-243`, `:268-269` | `--include` con regex inválida sale 0. Con `--run`, mutmut y Gradle no reciben el alcance y se ejecutan completos, contra `SKILL.md:30`. | Validar la regex; rechazar `--run` si no está acotado. |
| M6 `[V]` wrapper | `opencode-run.sh:84`, `:100-103` | `-- --auto` pierde el `--` y elude la exigencia de worktree. | Conservar `--` y tratar `--auto=*` igual que `--auto`. |
| M7 `[V]` | `recon_audit.sh:26` | Imprime credenciales completas en terminal, logs y contexto del modelo. | Mostrar ubicación y valor enmascarado. |
| M8 `[V]` | `scripts/eval_kit.py:743` | `--fail-on-miss` ignora errores: 4 de 5 casos con error dan código 0. | Fallar si hay algún error. |

### `anti-fraud-design`

| ID | Evidencia | Problema e impacto | Corrección |
|---|---|---|---|
| M9 `[V]` | `skills/anti-fraud-design/references/data-barriers.md:10` frente a `:22` | El `UNIQUE` incluye `recurso`: la misma clave con otro recurso crea otra fila en lugar del 409 exigido. `payments-and-payouts.md:109` usa otra composición. | Sacar `recurso` del `UNIQUE`, guardarlo y compararlo. |
| M10 `[V]` | `references/payments-and-payouts.md:65` frente a `SKILL.md:188` y `data-barriers.md:50` | «Libera al vencer» se aplica también al hold de riesgo, pero el núcleo prohíbe convertir el vencimiento en aprobación. | Liberación automática solo para la reserva contractual. |
| M11 `[V]` | `evals/anti-fraud-design/runs/2026-12-28-201446.md` y `…-202623.md`; `odd/tasks/anti-fraud-design-skill.md` | El 14/14 positivo es anterior al ajuste de la descripción. Después solo se repitieron los negativos: 15/16, con 1 timeout. La calidad de las respuestas no se ha medido. | Repetir los 14 positivos y registrar al menos un escenario de trabajo. |

### Otros skills

| ID | Evidencia | Problema e impacto | Corrección |
|---|---|---|---|
| M12 `[V]` simulado | `skills/adb-device-testing/scripts/cdp.mjs:125` frente a `:12` | `close` sin `--match` cierra todas las pestañas del teléfono. | Exigir `--match` o `--all`. |
| M13 `[V]` | `cdp.mjs:47-60` | Si se corta el WebSocket, sale 0 sin resultado. | Rechazar pendientes en `onclose` y añadir timeout. |
| M14 `[V]` con adb falso | `skills/adb-device-testing/scripts/adb-phone.sh:143-144`, `:152` | `down` elimina también túneles ajenos y anuncia éxito aunque `adb` falle. | Retirar solo lo creado y propagar fallos. |
| M15 `[V]` fecha | `skills/autonomy-tiers/references/lanes-and-quotas.md:6`, `:15-17`, `:45` | El modelo predeterminado tenía promoción hasta 13-dic-2026. Disponibilidad actual `[NO VERIFICADO]`. Las cuotas se revisan a 6 meses, como `tooling`. | Comprobar el modelo y mover las cuotas a un snapshot con revisión a 3 meses. |
| M16 `[V]` | `skills/agy/SKILL.md:34`, `:38-39`, `:50`; papercut de `agy` del 2026-12-20 | Mantiene IDs de modelo que el propio papercut declara obsoletos. | Actualizar el skill y cerrar el papercut. |
| M17 `[V]` | `skills/deployment-cost-expert/SKILL.md:18` | Dice «precios re-verificados», pero varias filas del snapshot siguen «Sin verificar». | Indicar «parcialmente» y completar filas. |
| M18 `[V]` | `skills/executive-summary-cloud/SKILL.md:64`, `:126`, `:220` | Tres límites distintos: 200, 250 y 300 palabras. | Fijar uno. |
| M19 `[V]` | `skills/anti-slop-pipeline/SKILL.md:60` | Una sección intermedia deja los pasos 3-6 bajo «Muestreo estocástico». | Moverla al final. |
| M20 `[V]` | `skills/mutation-testing/SKILL.md:33-34`; `real-integration-testing/SKILL.md:31-32`; `verification-metrics/SKILL.md:32`; `log-papercut/SKILL.md:34`; `anti-slop-pipeline/SKILL.md:48` | `bash skills/<x>/scripts/…` solo funciona dentro del toolkit; en otro proyecto da código 127. Rompe la portabilidad prometida. | Resolver la ruta desde la carpeta instalada del skill. |
| M21 `[V]` | `skills/secure-ssh-tunnels/references/ssh-config-templates.md:14-15`, `:65`, `:82-83` | Incluye una IP privada y un usuario que parecen reales `[S]`, y restringe `KexAlgorithms` para todos los hosts. | Usar marcadores y eliminar esa línea. |
| M22 `[V]` | `skills/secure-ssh-tunnels/SKILL.md:26` | El ejemplo «seguro» no fija la interfaz local. | `-L 127.0.0.1:8080:127.0.0.1:8080`. |
| M23 `[V]` texto; `[S]` ataque | `skills/inference-security-hardening/SKILL.md:74-79` | Presenta como «HARDENED» delimitadores que un dato sin escapar puede cerrar. | Escapar o serializar; no tratarlos como frontera de seguridad. |
| M24 `[V]` | `inference-security-hardening/SKILL.md:89` frente a `qlora-fine-tuning-guardrails/SKILL.md:115` | Recomendaciones de contexto opuestas (4096 frente a 8192 como mínimo). | Una sola fuente y un enlace. |
| M25 `[V]` | `standalone/ai-first-security-auditor/SKILL.md:63`; `skills/frontend-anti-slop-audit/SKILL.md:22`, `:77` | Una petición de auditoría lleva por defecto a editar código o crear una rama y un PR. | Separar «auditar» de «corregir». |
| M26 `[V]` | `standalone/ai-first-security-auditor/SKILL.md:59` | Usa como ejemplo CVE-2022-23529, que el [NVD marca como rechazado](https://nvd.nist.gov/vuln/detail/cve-2022-23529). | Sustituirlo. |
| M27 `[V]` texto; `[S]` impacto | `skills/file-organization/SKILL.md:67-70`, `:22` | Declara borrables `*.part` y `.nomedia`, y respalda en un directorio temporal. | Aislar en vez de borrar; respaldo persistente. |
| M28 `[V]` | `skills/test-strategy/SKILL.md:53` frente a `skills/real-integration-testing/SKILL.md:22` | Uno propone repositorios en memoria como stub; el otro dice «Nunca mockear». | Definir la excepción en un solo sitio. |

### Instalación, CI y gobierno

| ID | Evidencia | Problema e impacto | Corrección |
|---|---|---|---|
| M29 `[V]` | `install.sh:48` | `./install.sh --stack --dry-run` toma `--dry-run` como stack e **instala de verdad**: creó los 42 enlaces en un HOME de prueba. | Rechazar valores vacíos o que empiecen por `-`. |
| M30 `[V]` | `install.sh:98-111` | `--stack foo` termina con código 0 y 0 instalados. `--stack "supabase, react"` ignora `react` por el espacio. | Validar contra los stacks declarados y recortar espacios. |
| M31 `[V]` | `docs/agent-installation-spec.md:110` frente a `:68-75` | El fragmento Bash enlaza todo `external/`: 64 skills frente a los 37 de `install.sh`, incluidos packs que la propia guía reserva a cada proyecto. | Filtrar por `toolkit-skills` o delegar en `install.sh`. |
| M32 `[V]` | `.github/workflows/skills-health.yml:38-53` | `agy_run_test.sh` y `opencode_run_test.sh` existen, pero no corren en CI ni en `verify-pipeline.conf`. CI tampoco comprueba `CATALOG.md`. | Recorrer `tests/*_test.sh` y añadir un modo `catalog --check`. |
| M33 `[V]` | `AGENTS.md:25` | Sin test: `adb-phone.sh`, `cdp.mjs`, `perf_listener.py`. Tampoco lo tienen `toolkit.py` ni los dos `.py` de QLoRA, fuera de la letra de la regla. | Añadir tests con stubs. |
| M34 `[V]` | `evals/` | 23 de 32 skills propios no tienen evals. No es incumplimiento, porque la regla obliga a los nuevos, pero deja sin medir los disparadores. | Empezar por los skills con solapamientos (sección 8). |

## 4. Hallazgos bajos

| ID | Evidencia | Problema | Corrección |
|---|---|---|---|
| B1 `[V]` | `skills/adb-device-testing/scripts/__pycache__/perf_listener.cpython-312.pyc` | Bytecode versionado; `.gitignore` no lo cubre. | Retirarlo e ignorar `__pycache__/`. |
| B2 `[V]` | `CHANGELOG.md` | `autonomy-tiers` y `qlora-fine-tuning-guardrails` no tienen entrada de alta; solo aparecen en la nota del README (`:20`). | Añadirlas con su fecha. |
| B3 `[V]` | `CHANGELOG.md:77` | El gate de confirmación figura el 2026-12-08; su commit `65768ec` es del 2026-12-20. | Aclarar o corregir. |
| B4 `[V]` | `vendor/design-doc-mermaid/SOURCE.md:8`, `:15` | Dos fechas de sincronización: 2026-12-02 y 2026-11-07. | Unificar. |
| B5 `[V]` | `vendor/design-doc-mermaid/`; `docs/maintenance.md:83` | Copia sin texto de licencia, aunque la política lo exige. Upstream solo declara MIT en su README. | Pedir el archivo a upstream o documentar la excepción. |
| B6 `[V]` | `docs/maintenance.md:141` | El repositorio no tiene `LICENSE`. Ya figura como pendiente conocido. | Elegir una. |
| B7 `[V]` | `README.md`, árbol | No aparecen `tests/` ni `odd/`. | Añadirlos. |
| B8 `[V]` | `README.md:172` | Llama «candidatos» a Supabase y Vercel, ya integrados. La tabla de comunidad omite `HKUDS/CLI-Anything`. | Actualizar. |
| B9 `[V]` | `README.md:239`; `adapters/claude-code/agents/code-reviewer.md:4` | Se le pide revisar un diff, pero no tiene Bash para obtenerlo. | Documentar que el diff debe entregarse. |
| B10 `[V]` | `install.sh:78` | No detecta `"supabase>=2"` dentro de `dependencies = [...]` en `pyproject.toml`, aunque el README lo promete. | Ampliar el patrón. |
| B11 `[V]` | `install.sh:81` | Una palabra clave `"react"` cuenta como dependencia. | Leer las secciones de dependencias. |
| B12 `[V]` | `install.sh:30`, `:200` | Ejecutado mediante un symlink, crea un enlace roto `agents/*.md` y sale 0. | Resolver la ruta real y comprobar el glob. |
| B13 `[V]` | `install.sh:121` | Un enlace roto de una ubicación anterior se omite sin explicar cómo repararlo. | Aviso específico. |
| B14 `[V]` | `AGENTS.md`, bloque de verificación | El bucle de tests sale 0 aunque falle uno. | Acumular el código de salida. |
| B15 `[V]` | `scripts/toolkit.py:94`, `:262` | Un YAML mal formado termina en traza, sin nombrar el archivo. | Capturar `yaml.YAMLError`. |
| B16 `[V]` | `scripts/toolkit.py:891-896` | `catalog` escribe el archivo y sale 0 aunque haya errores. | No escribir si hay errores. |
| B17 `[V]` | `scripts/skill_usage.py:138` | Descarta en silencio nombres como `plugin:skill`. | Aceptar el prefijo o contar descartes. |
| B18 `[V]` | `scripts/skill_usage.py:145`, `:167` | `--source` admite texto libre, incluidas rutas, contra la promesa de privacidad. | Validarlo. |
| B19 `[V]` | `scripts/eval_kit.py:486-489` | Tras un timeout sobreviven procesos nietos. | Terminar el grupo de procesos. |
| B20 `[V]` | `mock-audit.sh:126`, `:135`, `:144` | No cuenta `assert.equal`; un archivo ilegible da OK; `08` se lee como octal. | Corregir los tres. |
| B21 `[V]` | `survivors-report.py:123-126` | Con mutantes `Pending` puede informar 100 %. | Fallar si quedan pendientes. |
| B22 `[V]` con stub | `adb-phone.sh:119` | Una comilla simple en la URL ejecuta comandos en el shell del teléfono. | Escapar o validar. |
| B23 `[V]` lectura | `README.md:183`; `oracle-lock.sh:168`; `mutation-scope.sh:164` | Se anuncia macOS, pero varios scripts requieren Bash 4 o `timeout`. No se probó en macOS. | Comprobar la versión y documentar requisitos. |
| B24 `[V]` | `skills/anti-fraud-design/SKILL.md:73`, `:237`, `:265` | No queda clara la precedencia entre PENDIENTE y NO-GO. | Definirla en la fase 9. |
| B25 `[V]` | `skills/anti-fraud-design/references/review-and-redress.md:27` frente a `:53` | Una línea no exige prueba nueva; la otra sí para reabrir. | Exceptuar el error propio. |
| B26 `[V]` | `skills/anti-fraud-design/references/verification.md:20`, `:24` | Etiqueta casos como «P0-01» aunque dice no asignar prioridad. | Usar `CAND-01`. |
| B27 `[V]` | `skills/autonomy-tiers/references/placement-rubric.md:11`, `:36`; `tier-matrix.md:16-18` | Asignan niveles distintos a los mismos casos. | Una sola tabla. |
| B28 `[V]` | `skills/ai-usage-report/SKILL.md:45`; `skills/qlora-fine-tuning-guardrails/SKILL.md:126` | Valores personales o de proyecto fijados (`@Jrgil20`, `maestro-yiyo`). | Usar marcadores. |
| B29 `[V]` | `skills/inference-security-hardening/references/testbench-cases.md` | No está enlazado desde el `SKILL.md`. | Enlazarlo. |
| B30 `[V]` | `skills/log-papercut/SKILL.md:44`; `papercut.sh:156` | Busca duplicados después de crear el reporte y repite el título como objetivo. | Deduplicar antes; añadir `--goal`. |
| B31 `[V]` | `papercuts/*/*.md` | Los 5 reportes siguen `open`. Dos tienen solución documentada y uno declara que no se corregirá. | Triage: cerrar esos 3 y atender los 2 de `agy`. |

## 5. Skills propios

Los 32 tienen metadata completa, estado `active`, fechas vigentes y menos de 500 líneas `[V]`. «Lint» indica las reglas con aviso: R1 disparadores, R2 recuperación de errores, R3 límites.

| Skill | Líneas | Actualizado | Revisar antes de | Volatilidad | Lint | Evals | Test de scripts | Problema principal |
|---|---:|---|---|---|---|---|---|---|
| `adb-device-testing` | 61 | 2026-11-08 | 2027-05-08 | tooling | R2 | No | No (0/3) | M12-M14; scripts sin test |
| `adversarial-verification` | 76 | 2026-12-02 | 2027-12-02 | conceptual | R2, R3 | No | Sí | M3, M4: gate eludible |
| `agy` | 84 | 2026-11-17 | 2027-05-17 | tooling | R2, R3 | No | Sí | M16: IDs obsoletos |
| `ai-usage-report` | 113 | 2026-11-07 | 2027-05-07 | tooling | R1, R2, R3 | No | — | B28: autor fijo |
| `anti-fraud-design` | 301 | 2026-12-28 | 2027-12-28 | conceptual | — | Sí | — | M9-M11 |
| `anti-slop-pipeline` | 103 | 2026-12-27 | 2027-06-27 | tooling | R2, R3 | No | Sí | M1, M2, M19 |
| `architecture-fitness-functions` | 77 | 2026-12-02 | 2027-06-02 | tooling | R2, R3 | No | — | Semgrep no se ejecuta en CI |
| `autonomy-tiers` | 91 | 2026-12-09 | 2027-06-09 | tooling | — | Sí | — | M15: promoción vencida |
| `blackbox-telemetry` | 63 | 2026-12-20 | 2027-06-20 | tooling | — | Sí | — | Sin hallazgos relevantes |
| `clean-architecture` | 42 | 2026-07-01 | 2027-07-01 | conceptual | R1, R2, R3 | No | — | H9: grep con falsos negativos |
| `cli-anything` | 133 | 2026-12-20 | 2027-06-20 | tooling | — | Sí | — | Sin hallazgos relevantes |
| `code-review` | 62 | 2026-07-01 | 2027-07-01 | conceptual | R1, R2, R3 | Sí | — | Sin hallazgos |
| `commit-and-pr` | 68 | 2026-07-01 | 2027-07-01 | conceptual | R1, R2, R3 | No | — | Sin hallazgos |
| `ddd-patterns` | 47 | 2026-07-01 | 2027-07-01 | conceptual | R1, R2, R3 | No | — | Sin hallazgos |
| `deployment-cost-expert` | 94 | 2026-11-07 | 2027-02-07 | pricing | R2, R3 | No | — | M17: verificación parcial |
| `executive-summary-cloud` | 221 | 2026-11-07 | 2027-11-07 | conceptual | R3 | No | — | M18: límites incompatibles |
| `file-organization` | 139 | 2026-12-03 | 2027-06-03 | tooling | — | Sí | — | M27: borrado y respaldo |
| `frontend-anti-slop-audit` | 77 | 2026-12-27 | 2027-12-27 | conceptual | — | Sí | — | M25: exige PR |
| `inference-security-hardening` | 128 | 2026-10-22 | 2027-04-22 | tooling | R2, R3 | No | — | M23, M24 |
| `log-papercut` | 69 | 2026-12-02 | 2027-06-02 | tooling | — | Sí | Sí | M20, B30 |
| `mutation-testing` | 99 | 2026-12-02 | 2027-06-02 | tooling | R2, R3 | No | Sí | H8, M5, M20 |
| `opencode` | 92 | 2026-12-02 | 2027-06-02 | tooling | R2, R3 | No | Sí | H7, M6 |
| `pic-lab-sim` | 89 | 2026-12-06 | 2027-06-06 | tooling | — | Sí | — | 2 papercuts por cerrar |
| `project-inception` | 102 | 2026-12-02 | 2027-12-02 | conceptual | R1, R2, R3 | No | — | Sin hallazgos relevantes |
| `property-based-testing` | 77 | 2026-12-02 | 2027-06-02 | tooling | R2, R3 | No | — | Sin hallazgos |
| `qlora-fine-tuning-guardrails` | 145 | 2026-11-12 | 2027-05-12 | tooling | R2, R3 | No | — | H3, H4, H5 |
| `real-integration-testing` | 76 | 2026-12-20 | 2027-06-20 | tooling | R2 | No | Sí | H8, M20 |
| `secure-ssh-tunnels` | 82 | 2026-10-22 | 2027-04-22 | tooling | R2, R3 | No | — | H6, M21, M22 |
| `tech-docs` | 71 | 2026-07-01 | 2027-07-01 | conceptual | R1, R2, R3 | No | — | Sin hallazgos relevantes |
| `test-strategy` | 76 | 2026-12-02 | 2027-12-02 | conceptual | R1, R2, R3 | No | — | M28: regla de stubs |
| `verification-metrics` | 82 | 2026-12-02 | 2027-06-02 | tooling | R2, R3 | No | Sí | M20: ruta no portable |
| `ai-first-security-auditor` | 75 | 2026-11-08 | 2027-04-14 | tooling | R2, R3 | No | Sí | H1, H2, M7, M25, M26 |

Los avisos del linter no bloquean CI. Por regla: R1 en 8 skills, R2 en 23 y R3 en 22.

## 6. Resultados de los comandos

| Comando | Código | Resultado |
|---|---:|---|
| `python3 scripts/toolkit.py validate` | 0 | 0 errores, 2 avisos de terceros, 0 vencidos |
| `python3 scripts/skill_lint.py` | 0 | 32 skills, 0 errores, 53 avisos, 8 sin avisos |
| `python3 scripts/skill_lint.py --skill anti-fraud-design --strict` | 0 | 0 avisos |
| `python3 scripts/eval_kit.py validate --strict` | 0 | 9 evals, 0 errores, 0 avisos |
| `bash -n install.sh` | 0 | Sintaxis correcta |
| `python3 scripts/toolkit.py catalog` y `git diff` | 0 | 70 elementos, sin diferencias: sincronizado |
| `verify-pipeline.sh` con el conf del repositorio | 0 | 11 de 11 checks en PASS |

Los 2 avisos de `validate`: `vendor/design-doc-mermaid` tiene 516 líneas, y `react-best-practices` declara otro nombre en su frontmatter.

| Test | Casos aprobados | | Test | Casos aprobados |
|---|---:|---|---|---:|
| `agy_run_test.sh` | 28 | | `papercut_test.sh` | 47 |
| `catch_rate_test.sh` | 16 | | `recon_audit_test.sh` | 27 |
| `eval_kit_test.sh` | 130 | | `rework_rate_test.sh` | 12 |
| `fitness_rules_test.sh` | 19 | | `skill_lint_test.sh` | 45 |
| `mock_audit_test.sh` | 19 | | `skill_usage_test.sh` | 92 |
| `mutation_scope_test.sh` | 31 | | `survivors_report_test.sh` | 19 |
| `opencode_run_test.sh` | 45 | | `verify_pipeline_test.sh` | 42 |
| `oracle_lock_test.sh` | 17 | | | |

Ningún test falló. `fitness_rules_test.sh` omitió la ejecución de las reglas porque `semgrep` no está instalado.

**Entorno:** Python 3.12.3, PyYAML 6.0.1, Bash 5.2.21. Faltan `semgrep`, `shellcheck`, `adb`, `dependency-cruiser` e `import-linter`.

### Pruebas de `install.sh` en un HOME temporal

| Caso | Resultado |
|---|---|
| Primera instalación | 42 enlaces: 37 skills y 5 agentes |
| Segunda ejecución | 0 nuevos, 42 ya estaban: idempotente |
| Skill ajeno con el mismo nombre | Omitido con aviso; contenido intacto |
| `--dry-run` solo | No escribe nada |
| Ruta de proyecto con espacios | Correcta |
| `--project --stack auto` | Detecta e instala solo los packs correspondientes |
| `--stack --dry-run`, stack inexistente, symlink | Fallos M29, M30 y B12 |

## 7. Inventario y estado de las carpetas

| Carpeta | Contenido | Estado |
|---|---|---|
| `skills/` | 31 skills propios | Todos en el árbol del README |
| `standalone/` | 1 skill, instalado aparte | Exclusión coherente con `install.sh` |
| `vendor/` | 5 copias de 3 repositorios | Con `SOURCE.md` y dentro de plazo. Ver B4 y B5 |
| `external/` | 4 submódulos, 9 skills declarados | Inicializados; commits iguales a los del catálogo |
| `adapters/` | 5 agentes de Claude Code | Instalan bien. Ver B9 |
| `catalog/` | 10 paquetes y 9 recursos de frontend | Válidos y vigentes |
| `evals/` | 9 skills y plantilla | Estructura válida. Runs solo en 3 |
| `tests/` | 15 suites | Todas pasan; 2 fuera de CI |
| `scripts/` | 4 herramientas | `toolkit.py` no tiene test |
| `papercuts/` | 5 reportes | Todos abiertos, sin duplicados |
| `odd/` | 2 tareas | Completas. Una conserva pendiente su copia en Engram (`odd/tasks/skill-quality-tooling.md:98`) |
| `docs/` | 5 documentos | Coherentes, salvo M31 |
| `.github/` | Workflow y Dependabot | Ver M32 |

**Licencias.** Tres submódulos incluyen `LICENSE`; `vercel-agent-skills` no, y el catálogo ya lo indica. `trailofbits/skills` (CC-BY-SA) solo se enlaza, conforme a la política.

**Próximos vencimientos.** El 2027-02-07 vencen `deployment-cost-expert`, 4 copias de `vendor/`, 6 entradas del catálogo y 3 skills externos: 14 elementos. El 2027-03-02 vence otro bloque grande. Conviene escalonarlos.

**Enlaces y secretos.** No encontré enlaces relativos ni anclas rotas en los Markdown propios. Una búsqueda por patrones no halló claves reales; no equivale a un escaneo completo ni cubre el historial de git.

## 8. Diseño global

**Fortalezas.** Una sola fuente de verdad, fechas verificables, procedencia clara de terceros, instalador conservador y documentación honesta sobre lo que falta.

**Riesgos y deuda**

1. **Falsos aprobados.** Falta una regla común: 0 elementos revisados no es éxito.
2. **Datos perecederos dentro de skills estables.** Modelos, cuotas y versiones caducan antes que su `review-by` (M15, M16).
3. **Listas de tests a mano.** CI y `verify-pipeline.conf` ya divergen de `tests/`.
4. **Reglas sin control automático.** Nada avisa si falta un test, un eval o una entrada en el CHANGELOG.
5. **Portabilidad.** Rutas internas (M20) y dependencias de Bash 4 limitan el uso fuera de este entorno.

**Solapamientos**

| Skills | Situación | Propuesta |
|---|---|---|
| `test-strategy` y `real-integration-testing` | Criterios opuestos sobre stubs | El primero decide qué probar; el segundo, la política de mocks |
| `qlora-fine-tuning-guardrails` e `inference-security-hardening` | Consejos opuestos de red y contexto | Llevar el despliegue al segundo y enlazarlo |
| `opencode`, `test-strategy` y `mutation-testing` | Disparadores cercanos `[S]` | Exigir intención de delegar en `opencode` |
| `code-review` y `adversarial-verification` | Ambos mencionan un diff `[S]` | Añadir evals negativos cruzados |

No recomiendo fusionar skills por ahora. Basta con aclarar límites y dejar una sola fuente por tema.

## 9. Prioridades

| Orden | Trabajo | Hallazgos |
|---:|---|---|
| 1 | Corregir `recon_audit.sh`, con tests | H1, H2, M7 |
| 2 | Retirar los consejos peligrosos de red y procesos | H5, H6, M29 |
| 3 | Hacer que los gates fallen si no verificaron nada | H3, H4, H8, M1-M5, M8 |
| 4 | Corregir el gate de OpenCode y llevar todos los tests a CI | H7, M6, M32, M33 |
| 5 | Corregir `anti-fraud-design` y repetir sus evals positivos | M9-M11 |
| 6 | Corregir `clean-architecture` y las contradicciones entre skills | H9, M20, M24, M28 |
| 7 | Actualizar modelos y cuotas; hacer triage de papercuts | M15, M16, B31 |
| 8 | Ampliar evals y cerrar la deuda documental | M34, bajos |

## 10. Método, límites y `[NO VERIFICADO]`

**Método.** La lectura detallada se repartió entre tres revisores del mismo modelo, según el protocolo de delegación de tus instrucciones. Repetí personalmente las pruebas de H2 (salvo el SQL en minúsculas), H3, H7, H8 (archivos sin seguimiento), H9, M1, M3, M7 y las de `install.sh`. Comprobé en el código H4, H5, H6 y M12. El resto procede de los revisores, incluida la fuga de H1.

**No se ejecutó**

- Teléfono real, túneles SSH, `fuser -k`, entrenamiento, OpenCode o `agy` reales, Stryker, mutmut, cargo-mutants, Semgrep ni macOS.
- Los ejemplos SQL de `anti-fraud-design` en PostgreSQL. M9 se reprodujo en SQLite.
- `toolkit.py external`, porque consulta repositorios remotos y tus instrucciones exigen autorización explícita.

**`[NO VERIFICADO]`**

- Si los submódulos y recursos externos están al día con upstream.
- Si las copias de `vendor/` son idénticas al upstream. Localmente, solo `design-doc-mermaid` cambió después de su incorporación, en la resincronización del 2026-12-02.
- La disponibilidad actual de los modelos de `autonomy-tiers`, `agy` y `opencode`.
- Los precios de `deployment-cost-expert`.
- El estado de CI en GitHub y la sincronización con `origin/main` más allá de la referencia local.
- La revisión adversarial externa citada en `odd/tasks/anti-fraud-design-skill.md`: no hay artefacto en el repositorio.

**Estado final.** El repositorio original sigue en `43ae1e6`, sin cambios.
