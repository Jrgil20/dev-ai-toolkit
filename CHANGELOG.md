# Changelog

Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/). Fechas en `YYYY-MM-DD`.

## 2026-12-30 · Técnicas de proyectos de referencia

### Agregado
- `skills/reference-patterns`: diez técnicas leídas en código de Google, el equipo de Go, Tailscale, VS Code, TanStack Query, HTTPX y nanochat. Se eligen por síntoma, con esfuerzo, riesgo, límites, comprobación y enlace al commit leído.
- Cinco archivos copiables sin dependencias (cuatro de TypeScript y uno de Python), con sus pruebas y la atribución del código adaptado.
- Suite `reference_patterns` y evals del skill. CI instala Node 24 para probar los archivos de TypeScript.

## 2026-12-30 · Colaboración para otros proyectos

### Agregado
- `skills/oss-contribution-kit`: añade a cualquier proyecto open source las invitaciones que elija su mantenedor (estrella, probar, reportar, proponer o programar), con badges, formularios de issue y `CONTRIBUTING.md` con reglas para agentes. Muestra una vista previa, no sobrescribe archivos, no escribe a través de enlaces simbólicos, conserva intacto el resto del README y no da estrellas automáticas.

## 2026-12-30 · Licencia MIT

### Agregado
- `LICENSE`: el contenido propio se publica bajo MIT. `vendor/` y `external/` conservan sus licencias; `README.md` lo aclara.

### Cambiado
- `CONTRIBUTING.md` y `skills/toolkit-contribute`: los aportes se publican bajo MIT, ya no hace falta acordarlo en cada issue.

## 2026-12-30 · Seguimiento de Claude en el PR #33

### Corregido
- H1 y H2: triaje con el estado actual y huella de la versión aceptada, también comprobada en PR. Retirar una etiqueta ausente no interrumpe el comentario del bot.
- H3 y H7: paginación sin `--slurp` y distinción entre C, C++ y C# al detectar duplicados.
- H4 y H6: volver a aceptar y retirar la aceptación de notas del mantenedor, sin distinguir mayúsculas en etiquetas.
- H5: los registros dañados no interrumpen la lista ni la limpieza. Se añadieron regresiones para H1 a H7.

## 2026-12-30 · Revisión independiente del PR #33

### Corregido
- A-01 y A-02: aprobación por operación y destino, vista previa sin persistencia, reemplazo y limpieza explícita de pendientes.
- M-01 y M-02: nueva revisión al cambiar el reporte, rechazo de estados incompatibles en PR y clasificación exclusiva.
- M-03 y M-04: formulario sin datos en la URL y búsqueda paginada por tipo, componente y resumen.
- B-01 y B-02: comentario según el estado actual y creación solo de etiquetas ausentes. Regresiones en ambas suites de colaboración.

## 2026-12-30 — Colaboración guiada por el agente

### Agregado
- `skills/toolkit-contribute`: con «quiero colaborar con dev-ai-toolkit», el agente prepara un reporte de error o una propuesta de mejora, sanea secretos y datos personales, muestra el texto exacto y solo lo envía con aprobación. Guarda un registro local de borradores y envíos.
- `CONTRIBUTING.md`, `SECURITY.md`, formularios de issue y plantilla de PR.
- `.github/workflows/contribution-intake.yml` y `scripts/contribution_intake.py`: etiquetan cada issue, piden lo que falta, avisan de posibles datos sensibles y exigen un issue `accepted` en los PR externos.
- Suites `contribute` y `contribution_intake`.

### Cambiado
- `install.sh`, `README.md` y `skills/log-papercut` sugieren la vía de colaboración.

## 2026-12-29 — Cierre de A-02 y A-06 tras la verificación de Astra

### Corregido
- `scripts/eval_kit.py run`: si el informe anterior no se podría conservar al guardar (por ejemplo, un archivo sin permiso de lectura en una carpeta sin permiso de escritura), sale con 2 antes del primer caso. Antes ejecutaba todos y fallaba al final.
- `scripts/eval_kit.py run`: un informe con enlaces duros se reescribe en su sitio, así que todos los enlaces muestran el contenido nuevo. `evals/README.md` explica cómo se guarda en cada caso.
- `skills/real-integration-testing/scripts/mock-audit.sh`: si falla `find`, `sort` o `git` al buscar archivos, sale con 2; al auditar una carpeta, también si contiene un subdirectorio ilegible. Antes podía decir que no había tests y salir con 0.

## 2026-12-29 — Correcciones de la revisión independiente (GPT-6.3 Astra)

### Agregado
- `scripts/toolkit.py`: `metadata.lang` solo admite `es` o `en`. El idioma real del cuerpo y los disparadores en español siguen a cargo de quien revisa.
- `odd/tasks/astra-review-2026-12.md`: decisiones, tareas y evidencia de estas correcciones.

### Cambiado
- `scripts/toolkit.py`: si `upstream-commit` o `upstream-commit-date` de `catalog/community.yaml` no corresponden al submódulo fijado, `validate`, `catalog` y `catalog --check` fallan (antes `validate` solo avisaba y bastaba regenerar `CATALOG.md` para pasar CI con datos viejos).

### Corregido
- `skills/adb-device-testing/scripts/adb-phone.sh`: `down` comprueba el destino de cada túnel antes de retirarlo. Si otra herramienta lo sustituyó, lo conserva y avisa.
- `scripts/eval_kit.py run`: comprueba que puede guardar el informe antes de ejecutar el primer caso. Si el guardado falla al final, conserva el informe anterior, deja el nuevo en la carpeta temporal del sistema y sale con 2.
- `skills/anti-slop-pipeline/scripts/mutmut-gate.py`: sale con 2 si las categorías suman más que el total de mutantes.
- `skills/real-integration-testing/scripts/mock-audit.sh`: ya no omite archivos con comillas u otros caracteres especiales en el nombre.
- `scripts/toolkit.py`: una clave que no es texto en `catalog/agents.yaml` se reporta como error, sin traza.
- `tests/ci_config_test.sh`: ejecuta el bucle de suites del workflow con suites de prueba, en vez de solo buscar su texto.
- `tests/install_test.sh`: la detección de stacks comprueba también el código de salida del instalador.

## 2026-12-29 — Actualización de submódulos y acciones de CI (Dependabot, PR #28 a #32)

### Cambiado
- `external/cloudflare-security-audit`: de `c1c8a8c` a `ff8913c` (2026-12-17). Upstream rehizo `security-audit`: la auditoría completa usa ahora por defecto una revisión por unidades que solo lee código, hay un modo de revisión de diffs y la auditoría de seis fases queda como opción. Incluye un chequeo de dependencias que consulta OSV y los registros de paquetes, previa aprobación.
- `external/netlify-context-and-tools`: de `eb34416` a `3df2a66` (2026-12-08, v1.10.0). Los tres skills que instala este kit no cambian.
- `external/vercel-agent-skills`: de `5a37a63` a `18e8440` (2026-12-11). Las guías compiladas pasan de `AGENTS.md` a `REFERENCE.md`; en este kit afecta a `react-best-practices`.
- `catalog/community.yaml`: commits, fechas de revisión y descripción de `security-audit` al día; `CATALOG.md` regenerado.
- CI: `actions/checkout` de 4.4.0 a 7.0.1 y `actions/setup-python` de 5.6.0 a 7.1.0, fijadas por SHA.

## 2026-12-29 — Convención de idioma de los skills

### Agregado
- `AGENTS.md` y `docs/skill-design-rules.md`: convención de idioma. Los skills existentes no se traducen en masa; los nuevos y las reescrituras mayores van en inglés (`metadata.lang: "en"`) y conservan los términos disparadores en español en la `description`; la documentación humana sigue en español neutro.

## 2026-12-28 — Correcciones de la auditoría de ronda 2 (Claude Opus 5.6)

### Agregado
- `scripts/skill_lint.py`: regla R5 (ERROR) para comandos con `SKILL_DIR`: comilla cerrada tras la ruta, script existente y variable definida en cada bloque bash.
- `catalog/agents.yaml`: fechas y hash de cada subagente, escritos por `toolkit.py catalog`; `catalog --keep-agent-dates` para cambios solo de formato.
- `skills/anti-slop-pipeline/scripts/mutmut-gate.py` y alternativas de mutación para mutmut y Gradle en la plantilla; `verify-pipeline.sh` exporta `SKILLS_DIR`.
- `skills/log-papercut/scripts/papercut.sh`: `--goal`, aviso de duplicados abiertos y `--allow-duplicate`.
- Suites nuevas: `adb_phone`, `cdp`, `perf_listener`, `ci_config`, `clean_architecture_patterns`, `mutmut_gate` y `skill_commands`. Las existentes cubren ahora arreglos que se podían deshacer sin que fallara nada.

### Cambiado
- `scripts/toolkit.py`: las fechas de los agentes ya no salen del historial git, así que `catalog --check` no cambia por el día del commit, `[skip-date]`, un squash o un rebase. `--check` compara también el encabezado y valida su fecha.
- `scripts/toolkit.py`: `catalog` y `catalog --check` fallan si un submódulo no está inicializado o no está en el commit fijado (antes se borraban sus filas con código 0).
- `skills/adb-device-testing`: `cdp.mjs close` exige `--match` o `--all`; `adb-phone.sh down` deshace solo lo que creó el script, por teléfono.
- `skills/qlora-fine-tuning-guardrails/assets/audit_dataset.py`: mide sobre el total de respuestas y limita las vacías, `null` o de solo puntuación (`--max-empty-pct`, 5 %); admite `messages`.
- `skills/opencode/scripts/opencode-run.sh`: `--gate` usa `pipefail`, rechaza un comando vacío y no se combina con ninguna forma de `-w`.
- `skills/mutation-testing/scripts/survivors-report.py`: los mutantes `Pending` cuentan como no detectados y hacen fallar `--min-score`.
- `standalone/ai-first-security-auditor/scripts/recon_audit.sh`: los hallazgos muestran solo `archivo:línea:NOMBRE=***`; la auditoría de dependencias necesita `node` además de `npm`.
- CI: permisos de escritura solo en el informe mensual, que ya no depende de los tests; acciones fijadas por SHA (Dependabot las actualiza); mensaje de ayuda si falla `catalog --check`. `verify-pipeline.conf` corre los mismos controles que CI y todas las suites.

### Corregido
- Seis skills: 13 comandos `"$SKILL_DIR/…` tenían la comilla sin cerrar y no se podían ejecutar; quedaban además rutas `skills/…` que no existen en otros proyectos.
- `tests/toolkit_test.sh`: usa un kit de prueba con fechas relativas; ya no falla al editar un skill después del 2026-12-29.
- `install.sh`: la detección de stacks no ejecuta módulos Python del proyecto (`json.py`…), tampoco con `--dry-run`; `--stack` en blanco sale con 2 en vez de instalarlo todo; lee solo dependencias declaradas (CRLF, BOM, extras, Poetry, grupos); tolera `CDPATH` y clones usados por un enlace.
- `scripts/eval_kit.py run`: Ctrl-C, SIGTERM, SIGHUP y el timeout terminan la CLI y su grupo de procesos; valida `--timeout` y `--out` antes de ejecutar.
- `scripts/toolkit.py`: YAML válido con tipos inesperados se reporta como error, sin traza. `skill_lint.py`: una raíz sin skills sale con 2.
- `recon_audit.sh`: un fallo de `npm audit` o un archivo ilegible deja el escaneo incompleto (código 2) sin ocultar lo encontrado; no quedan temporales.
- `mutation-scope.sh`: con cargo-mutants, `--run` incluye archivos sin `git add` sin tocar el índice; los comandos impresos escapan los nombres.
- `oracle-lock.sh`: la cabecera se exige en la primera línea. `papercut.sh`: el nombre no depende de la configuración regional.
- `skills/clean-architecture/references/dependency-rules.md`: detecta de nuevo `from infrastructure…` y `from "../infrastructure/x"`; un `grep` fallido o 0 archivos no cuenta como limpio.
- `skills/anti-slop-pipeline/SKILL.md`: los pasos 3 a 6 vuelven a su sitio.
- `skills/adb-device-testing`: `cdp.mjs` termina con error si la conexión se corta o no responde; `down` conserva lo pendiente si falla; la URL de `open` se escapa para el shell del teléfono.
- `skills/secure-ssh-tunnels`: sin `fuser -k`. `skills/inference-security-hardening`: escapa `user_query` y no presenta las etiquetas como aislamiento.

## 2026-12-28 — Auditoría integral (Claude Opus 5.6) y correcciones

### Agregado
- `docs/audits/2026-12-28-auditoria-claude-opus-5.6.md`: informe de la auditoría integral (Claude Opus 5.6, modo Standard de Perplexity Computer; `main` en `43ae1e6`; 0 críticos, 9 altos, 34 medios, 31 bajos).
- `README.md`: sección «Auditoría» (modelo, fecha y enlace), `tests/` y `odd/` en el árbol, fila de `HKUDS/CLI-Anything` en la tabla de comunidad.
- `tests/qlora_guardrails_test.sh` y `tests/install_test.sh`: pruebas para los arreglos de QLoRA e `install.sh`.
- `scripts/toolkit.py`: `catalog --check` para verificar sincronía sin escribir.

### Corregido
- `standalone/ai-first-security-auditor/scripts/recon_audit.sh`: `npm audit` sobre copia de manifiestos, entorno limpio y registry oficial; detecta `postgresql://` y `using (true)` en minúsculas; sin `npm` el scan queda incompleto (exit 2); secretos enmascarados.
- `skills/qlora-fine-tuning-guardrails`: `audit_dataset.py` cuenta todas las respuestas y exige respuestas útiles; `e2e_healthcheck.py` aplica diversidad ≥ 0,45, velocidad ≥ 15 palabras/s y detección de bucles; `--host 127.0.0.1` y tamaños de contexto alineados con `inference-security-hardening`.
- `skills/secure-ssh-tunnels`: sin `fuser -k` sobre puertos ajenos; bind explícito `127.0.0.1`; plantillas con marcadores y sin `KexAlgorithms` global.
- `skills/opencode/scripts/opencode-run.sh`: `--gate` incompatible con `-w/--worktree`; `--auto=*` y `--auto` tras `--` respetan la exigencia de worktree.
- `skills/mutation-testing/scripts/mutation-scope.sh`: incluye archivos sin `git add`, rutas relativas desde subdirectorios, valida `--include` y rechaza `--run` sin alcance (mutmut/Gradle).
- `skills/real-integration-testing/scripts/mock-audit.sh`: incluye archivos sin seguimiento, rutas relativas, cuenta `assert.equal`, marca ilegibles, evita octal con ceros iniciales.
- `skills/clean-architecture/references/dependency-rules.md`: grep ampliado (alias, relativos, `sqlalchemy.orm`, etc.) y presentado como heurística con enlace a `architecture-fitness-functions`.
- `skills/anti-slop-pipeline/scripts/verify-pipeline.sh`: falla con 0 checks ejecutados y usa `bash -o pipefail`.
- `skills/adversarial-verification/scripts/oracle-lock.sh`: exige cabecera y al menos una entrada; rechaza symlinks.
- `scripts/eval_kit.py`: `--fail-on-miss` falla ante errores; timeout mata el grupo de procesos.
- `install.sh`: `--stack` valida valor y stacks, recorta espacios, detecta dependencias reales (no palabras clave), resuelve su ruta real vía symlink, avisa de enlaces rotos y comprueba agentes.
- `scripts/toolkit.py`/`scripts/skill_usage.py`: YAML inválido reportado con archivo; `catalog` no escribe con errores; hook acepta `plugin:skill`; `--source` validado.
- `scripts/toolkit.py`: `catalog --check` es determinista entre días y zonas horarias (estado sin días relativos y fecha de referencia tomada del encabezado de `CATALOG.md`); los archivos con cambios sin commitear (p. ej. agentes) cuentan como actualizados hoy, para que el catálogo generado antes de commitear coincida con CI después del commit. `CATALOG.md` regenerado tras el commit de correcciones y prueba nueva `tests/toolkit_test.sh`.
- Skills y referencias: fechas/IDs actualizados (`agy`, `autonomy-tiers`, `deployment-cost-expert`, `executive-summary-cloud`, `ai-usage-report`, `test-strategy`, `file-organization`, `frontend-anti-slop-audit`, `anti-fraud-design`, `inference-security-hardening`), `SKILL_DIR` en ejemplos de scripts, enlace `testbench-cases.md`, precedencia NO-GO/PENDIENTE y demás ajustes de la auditoría.
- `CI` (`.github/workflows/skills-health.yml`): corre todos los `tests/*_test.sh` y `catalog --check`. `AGENTS.md` propaga el fallo del bucle de tests.
- `vendor/design-doc-mermaid/SOURCE.md`: una sola fecha de sincronización; `docs/maintenance.md` documenta la excepción de licencia declarada solo en README.
- `git`: retirado bytecode versionado; `.gitignore` cubre `__pycache__/` y `*.pyc`.

## 2026-12-28 — Skill `anti-fraud-design` para sistemas públicos

### Agregado
- `skills/anti-fraud-design/SKILL.md`: diseño, revisión y endurecimiento de controles antifraude para productos abiertos al público (registro libre, invitados, multicuenta/sybil, promociones/trials/referidos, UGC, APIs/cuotas, pagos/payouts/contracargos, ATO/soporte, offline/custodia). Procedimiento de 10 fases con invariantes, barreras en datos, confianza progresiva, holds/doble control, verificación adversarial y dictamen GO/NO-GO; incluye límites, recuperación de errores y formato de reporte.
- `skills/anti-fraud-design/references/`: 7 referencias de carga progresiva (`data-barriers.md`, `public-trust.md`, `abuse-surfaces.md`, `payments-and-payouts.md`, `review-and-redress.md`, `offline-custody.md`, `verification.md`).
- `evals/anti-fraud-design/triggers.yaml` y `prompts.md`: 14 disparadores y 16 no-disparadores bilingües (incluye fronteras con KYC legal, incidentes, PR de UI, tests y procesos internos), más 7 escenarios de trabajo sintéticos realistas (bonos, API/cuotas, marketplace/payouts, entrega offline, golden positivo acotado con mutaciones, contradicción material PENDIENTE y caso fuera de alcance).
- `README.md`: entrada de `anti-fraud-design/` en el árbol de skills.
- `CATALOG.md`: regenerado con `python3 scripts/toolkit.py catalog`.

### Notas
- El cuerpo es portable: no depende de un lenguaje, framework, base de datos ni proveedor de pagos concreto. Las referencias de pagos citan ejemplos de proveedores (Stripe, Adyen) y PCI SSC como fuentes primarias; el resto son diseños e hipótesis marcados como tales, sujetos a validación local.

## 2026-12-27 — README sincronizado con skills y docs actuales

### Corregido
- `README.md`: el árbol de `skills/` ahora lista los 5 skills que faltaban (`opencode/`, `file-organization/`, `pic-lab-sim/`, `qlora-fine-tuning-guardrails/` y `autonomy-tiers/`), con una línea descriptiva cada uno.
- `README.md`: se quitó la nota obsoleta "🚧 falta references/templates.md" de `project-inception/` (el archivo ya existe).
- `README.md`: el árbol de `docs/` incluye `confirmation-gate.md`, `skill-design-rules.md` y `usage-telemetry.md`, que ya estaban enlazados en el texto.

## 2026-12-27 — Skill `frontend-anti-slop-audit`

### Agregado
- `skills/frontend-anti-slop-audit/SKILL.md`: checklist y procedimiento de auditoría anti-AI-slop para frontend/UX en 5 pilares (hit targets y semántica, estados de carga y red, feedback y resiliencia, accesibilidad y layout móvil, densidad de texto y microcopy anti-verborrea), con reglas de ejecución, límites explícitos, recuperación de errores y formato de reporte para PR.
- `evals/frontend-anti-slop-audit/triggers.yaml` y `prompts.md`: 5 disparadores, 3 no-disparadores y 3 prompts de evaluación (incluye caso borde de filtros locales vs. remotos).
- `README.md`: entrada de `frontend-anti-slop-audit/` en el árbol de skills y mención en las secciones de verificación anti-slop y anti-slop de interfaz.
- `CATALOG.md`: regenerado con `python3 scripts/toolkit.py catalog`.

### Cambiado
- `skills/anti-slop-pipeline/SKILL.md`: enlace cruzado a `frontend-anti-slop-audit` en la tabla del marco de trabajo y fechas `updated`/`review-by` actualizadas.

## 2026-12-20 — Papercut de feedback en OpenCode con DeepSeek

### Agregado
- `papercuts/opencode/2026-12-20-205048-opencode-tui-con-deepseek-queda-minutos-sin-feedback-durante.md`: reporte de fricción real (estado `open`, sin fix aplicado) sobre silencios de varios minutos en el TUI de OpenCode con `opencode-go/deepseek-v4.1-flash` (variante `max`) durante tools síncronos largos; evidencia de dos sesiones del 2026-12-20 (hasta 601.3 s en una tool y 18 de 350 mensajes del asistente con texto visible).

## 2026-12-20 — Skill `cli-anything` y entrada CLI-Anything en el catálogo

### Agregado
- `catalog/community.yaml`: entrada `hkuds-cli-anything` (`HKUDS/CLI-Anything`, Apache-2.0, commit `34f5195`, `cli-anything-hub` `0.4.1`) como enlace de instalación bajo demanda (sin submódulo, sin vendor y fuera de `install.sh`).
- `skills/cli-anything/SKILL.md`: skill en inglés (`metadata.lang: "en"`) que explica cuándo preferir CLI frente a MCP (ahorro de tokens, `--json`, determinismo), orden de decisión fijo, instalación bajo demanda con confirmación previa, uso de `cli-hub`, generación de harnesses en 7 fases y tabla de errores y recuperación.
- `skills/cli-anything/references/install-matrix.md`: comandos verificados de instalación bajo demanda por herramienta (`pip`/`pipx`, `npx skills`, Claude Code, Cursor, OpenCode, Codex).
- `evals/cli-anything/triggers.yaml` y `prompts.md`: 4 disparadores, 4 no-disparadores y 3 prompts de evaluación por trayectoria.
- `README.md`: entrada de `cli-anything/` en el árbol de skills.
- `CATALOG.md`: regenerado con `python scripts/toolkit.py catalog`.

## 2026-12-20 — `blackbox-telemetry` actualizado a blackboxd v0.2.0

### Cambiado
- `skills/blackbox-telemetry/SKILL.md`: documenta la anomalía `crypto_mining` (severidad `critical`, escaneo heurístico de `/proc` cada ~5 s, cooldown de 60 s por PID+nombre, `message` con PID/nombre/motivo) y precisa que la atribución general por proceso sigue sin existir; `updated`/`review-by` renovados.
- `skills/blackbox-telemetry/references/linux-daemon.md`: procedencia actualizada al `main` upstream `a387a0a` / v0.2.0 (PR #1 integrado, PR #2 mergeado, fork con tags `v0.1.0`/`v0.2.0` sincronizados), nuevo sha256 del binario y instrucciones de recompilación con 15 tests; nota de que el release v0.2.0 solo trae instalador Windows.
- `evals/blackbox-telemetry/`: nuevo disparador y prompt 4 para alertas de criptominería; prompt 2 actualizado.

## 2026-12-20 — `mock-audit.sh` para crates Rust

### Corregido
- `skills/real-integration-testing/scripts/mock-audit.sh`: poda directorios de control de versiones y artefactos de compilación (`.git`, `node_modules`, `target`, `.venv`, `venv`, `dist`, `build`, `.next`, `.tox`, `__pycache__`), detecta tests inline `#[cfg(test)]` / `#[test]` en archivos `.rs` y contabiliza las macros `assert!` y `matches!`.
- `tests/mock_audit_test.sh`: prueba de regresión con crate Rust que verifica la exclusión de `target/` y la auditoría de `src/main.rs`.
- `CATALOG.md`: actualizado con las fechas vigentes de `real-integration-testing`.

## 2026-12-20 — Papercuts de `agy`

### Agregado
- `papercuts/agy/`: 2 reportes de fricción reproducibles en estado `open` (IDs de modelo obsoletos en `skills/agy/SKILL.md` frente a `agy models`, y salida 65 de `agy-run.sh` en `--mode plan` headless ante comandos shell de solo lectura sin regla `command(...)` ni restricción explícita).

## 2026-12-19 — Skill `blackbox-telemetry`

### Agregado
- `skills/blackbox-telemetry/SKILL.md`: flujo read-only para consultar la telemetría local de `blackboxd` (CPU, RAM, `load1`, disco a 1 Hz) por MCP o HTTP, interpretar anomalías y declarar límites del daemon Linux; recuperación ante servicio caído o MCP ausente.
- `skills/blackbox-telemetry/references/linux-daemon.md`: endpoints, fallback `curl`, operación del systemd de usuario, esquema de la DB SQLite, registro MCP en clientes, procedencia del binario y actualización.
- `evals/blackbox-telemetry/triggers.yaml` y `prompts.md`: 5 disparadores, 3 no-disparadores y 3 prompts de resultado (incluye el caso de daemon caído).
- `CATALOG.md`: entrada generada.

## 2026-12-08 — Gate de confirmación antes de ejecutar

### Agregado
- `docs/confirmation-gate.md`: contrato portable para detener la ejecución cuando una ambigüedad
  cambia arquitectura, alcance, costo o entregables; exige declarar fuente de verdad, supuestos y
  verificación antes de construir, correr o enviar. Incluye primer turno solo lectura y confirmación
  explícita de arquitectura.
- `AGENTS.md`: regla que obliga a aplicar el gate en este repositorio.
- `README.md`: principio de filosofía y enlace al contrato.

### Contexto
- Cierre del fallo del Taller 2 de Simio: se construyó y envió una entrega con la arquitectura
  equivocada (cinco estaciones dedicadas en lugar de un solo `Server` con capacidad total `N`) por
  no confirmar la interpretación de la fuente antes de ejecutar.

## 2026-12-06 — Skill `pic-lab-sim`

### Agregado
- `skills/pic-lab-sim/SKILL.md`: flujo para simular prácticas PIC16F84A/16F877A con gputils, SDCC y un emulador PIC14; verificación del firmware por ejecución, generación de diagramas y capturas, y cierre del informe de laboratorio con una hoja por montaje. Incluye tabla de errores conocidos y recuperación.
- `skills/pic-lab-sim/references/toolchain.md`: versiones y comandos verificados, arranque mínimo (`GOTO main`) para evitar el `crt0` roto de SDCC-pic14, palabras de configuración `0x3FF1`/`0x3F71` y checklist del `.hex`.
- `skills/pic-lab-sim/references/proteus.md`: límites de la demo (no guarda ni simula diseños propios), compatibilidad de los `.hex` con ISIS, componentes y fallos típicos (LVP, LCD, teclado, ánodo común).
- `skills/pic-lab-sim/references/informes.md`: plantilla de laboratorio, reglas de maquetación (incluido el `<img>` sin `>` que rompe el tamaño de las figuras) y checklist de errores técnicos detectados en una entrega real.
- `evals/pic-lab-sim/triggers.yaml` y `prompts.md`: 4 disparadores, 3 no-disparadores y 3 prompts de trayectoria.
- `papercuts/pic-lab-sim/`: 2 reportes de fricción real de tooling (arranque de SDCC y headers de gpasm con espacios).
- Revisión técnica: `GOTO` acotado a 11 bits (`main < 0x800`), advertencia de `.data`/`.bss` sin `crt0`, prescaler 1:256 explícito y receta de antirrebote corregida (flag en ISR + temporización fuera); referencias generalizadas con rutas Linux/macOS.
- `CATALOG.md`: entrada generada.

## 2026-12-05 — Guía de puente bidireccional entre agentes (WireGuard + HTTP)

### Agregado
- `docs/agent-bridge.md`: documentación completa de `agent-bridge` v0.2 sobre WireGuard `wg0` (`10.10.0.0/30`), incluyendo persistencia SQLite WAL, logs NDJSON rotativos, rate limiting por peer, streaming NDJSON chunked (`/tasks/<id>/events?since=`), cancelación de tareas, permisos headless por tarea (`--settings`), shim MCP stdio (`bridge_mcp.py`), sincronización con repositorio Git bare + hook `post-receive`, persistencia (`systemd --user` + linger / Task Scheduler) y hallazgos verificados Linux ↔ Windows.

## 2026-12-03 — Skill `file-organization`

### Agregado
- `skills/file-organization/SKILL.md`: flujo de organización y limpieza segura de home, Downloads, documentos, música, fotos, tarjetas SD, cachés y temporales; incluye auditoría read-only, copia previa, deduplicación por SHA-256, clasificación por contenido, reglas de basura, montajes, credenciales y verificación de integridad.
- `evals/file-organization/triggers.yaml` y `prompts.md`: 5 disparadores, 3 no-disparadores y 3 prompts de resultado.
- `CATALOG.md`: entrada generada.

## 2026-12-02 — Runner `agy` en `eval_kit.py`

### Agregado
- `scripts/eval_kit.py`: soporte para `--runner agy` en el subcomando `run` (ejecuta `agy -p ... --output-format stream-json --print-timeout ...`, detecta activación vía lectura de `SKILL.md` en `step_update`, registra `Runner` en Markdown/JSON y verifica instalación en rutas de Antigravity).
- `tests/eval_kit_test.sh`: pruebas con un stub de `agy` en `stream-json`, manejo de errores, `--dry-run`, `--json` y detección de instalación en `~/.gemini/antigravity-cli/skills` y `.agent/skills`.
- `evals/README.md`: documentado `--runner opencode|agy` y la detección de activación en `agy`.

## 2026-12-02 — Catálogo de recursos anti-slop para frontend/UI

### Agregado
- `catalog/frontend-anti-slop.yaml`: registro de 9 recursos externos anti-AI-slop para frontend/UI en 4 capas, con reglas operativas obligatorias (Lazy Install, exclusión mutua y jerarquía de prioridades), comandos de instalación bajo demanda, dependencias verificadas, disparadores, notas y matriz de routing.
- `scripts/toolkit.py`: carga, valida y renderiza el registro; las entradas participan del chequeo de `review-by`.
- `scripts/toolkit.py external`: además de los submódulos, compara el commit fijado de cada recurso con el HEAD upstream vía `git ls-remote`, sin clonar.
- `.github/workflows/skills-health.yml`: el reporte mensual incluye los recursos externos bajo demanda con commits nuevos upstream.
- `.github/dependabot.yml`: aclarado que Dependabot solo mueve submódulos; el registro lazy se vigila con `toolkit.py external`.
- `CATALOG.md`: sección "Recursos externos anti-AI-slop para frontend/UI (bajo demanda)" (regenerado).
- `README.md`: resumen por capas, jerarquía, enlaces al registro y alcance del chequeo remoto.
- `docs/maintenance.md`: ubicación del registro y rutina de revisión.

### Nota
- Ninguna herramienta se instaló, clonó ni agregó como dependencia; `install.sh` no lee este registro.

## 2026-12-02 — Calidad de skills: linter, evals, uso y papercuts

### Agregado
- `scripts/skill_lint.py`: linter determinista de diseño para skills propios (disparadores en la `description`, recuperación de errores, límites de uso y prohibición de `.mcp.json`), con `--strict`, `--skill`, `--root` y `--json`.
- `docs/skill-design-rules.md`: reglas, origen (prácticas de Uber para skills a escala) y criterios manuales que no se automatizan.
- `evals/` y `scripts/eval_kit.py`: casos de activación (debe/no debe disparar), prompts reales, plantilla, semilla para `code-review` y `log-papercut`, hoja de ejecución con protocolo 5/80/15 y ablación, y runner del circuito local (`run`) que mide activación en sesiones limpias y aísla efectos secundarios con `PAPERCUTS_ROOT`.
- `scripts/skill_usage.py` y `docs/usage-telemetry.md`: telemetría local en `$XDG_STATE_HOME/dev-ai-toolkit/usage.jsonl` (skill, disparo, agente, commit), hook `PostToolUse` y reporte de skills sin uso; nunca guarda prompts ni archivos.
- `skills/log-papercut/`: skill y `scripts/papercut.sh` para registrar fricción estructurada en `papercuts/<skill>/`, con `references/report-format.md`, loop de triage en `papercuts/README.md` y aislamiento por `PAPERCUTS_ROOT` para evals.
- `tests/skill_lint_test.sh`, `tests/eval_kit_test.sh`, `tests/skill_usage_test.sh` y `tests/papercut_test.sh`.
- `README.md`, `AGENTS.md` y `docs/maintenance.md`: secciones de calidad de skills, comandos de verificación y cadencia de revisión/retiro.
- `.github/workflows/skills-health.yml`: corre el linter, valida las evals y ejecuta los tests nuevos.
- `CATALOG.md` regenerado con `log-papercut`.

## 2026-12-02 — Revisión de vigencia

### Cambiado
- `skills/project-inception`: agregadas las seis plantillas referenciadas; el skill pasa a `active` y actualiza sus fechas de revisión.
- `adapters/claude-code/agents/`: precisadas instrucciones de búsqueda, evidencia, selección de tests y redacción de datos sensibles.
- `external/netlify-context-and-tools` y `external/vercel-agent-skills`: actualizados a los commits revisados; metadatos de upstream y verificación renovados.
- `vendor/design-doc-mermaid`: verificada la copia contra upstream sin cambios de contenido; renovadas sus fechas de sincronización y revisión.
- `CATALOG.md` regenerado.

## 2026-12-02 — Delegación proactiva en el skill opencode

### Agregado
- `.gitignore`: ignora `.atl/`, estado local del registro de skills.

### Cambiado
- `skills/opencode/SKILL.md`: agregada la sección "Proactive delegation during planning" y ampliada la descripción para indicar cuándo delegar pasos acotados durante la planificación; actualizadas las fechas `updated`/`review-by`.

## 2026-12-02 — Marco de verificación anti-slop

### Agregado
- `skills/mutation-testing`: verificación incremental por mutación sobre diff o dominio crítico (StrykerJS, mutmut, PIT, cargo-mutants), con `scripts/mutation-scope.sh` y `scripts/survivors-report.py`.
- `skills/property-based-testing`: diseño y revisión de pruebas basadas en propiedades sobre invariantes (fast-check, Hypothesis, proptest), con `references/property-catalog.md` y `references/oracle-review-checklist.md`.
- `skills/architecture-fitness-functions`: codificación de reglas arquitectónicas bloqueantes (dependency-cruiser, import-linter, ArchUnit, ArchUnitNET, Semgrep, ESLint, Ruff), con `references/rules-by-stack.md`, plantillas en `assets/` y 4 reglas Semgrep con fixtures emparejados (`ruleid:`/`ok:`).
- `skills/adversarial-verification`: separación de contexto entre implementador y falsificador con bloqueo criptográfico de contratos y tests de aceptación (`scripts/oracle-lock.sh`, `references/contract-template.md`, `references/falsifier-prompt.md`).
- `adapters/claude-code/agents/falsifier.md`: subagente verificador adversarial en contexto limpio que precarga `adversarial-verification` y `property-based-testing`, con modos `exhaustivo` (dominio crítico) y `muestreo` (selección sorpresa de vectores en cambios rutinarios).
- `skills/real-integration-testing`: política de cero mocks por defecto con Testcontainers por stack, fakes estrictos, contract testing (`oasdiff`, Pact) y `scripts/mock-audit.sh`.
- `skills/verification-metrics`: 4 métricas empíricas anti-slop (mutation score, tasa de captura automática vs. humana, retrabajo/reverts en 7 días y tiempo de revisión enfocado al oráculo), con `references/escape-ledger.md`, `scripts/catch-rate.sh` y `scripts/rework-rate.sh`.
- `skills/anti-slop-pipeline`: marco integrador en 4 capas (*cheapest-first*) con `scripts/verify-pipeline.sh` (incluyendo muestreo estocástico auditable `--sample` + `--seed` en capas ≥ 2 manteniendo Capa 1 siempre al 100 % para evitar complacencia del agente), `references/adoption-ratchet.md`, `references/layer-catalog.md` y `assets/verify-pipeline.conf.example`.
- `verify-pipeline.conf`: configuración raíz de dogfooding que valida este repositorio en Capas 1 y 3.
- Suites de pruebas sin red: `tests/mutation_scope_test.sh`, `tests/survivors_report_test.sh`, `tests/fitness_rules_test.sh`, `tests/oracle_lock_test.sh`, `tests/mock_audit_test.sh`, `tests/catch_rate_test.sh`, `tests/rework_rate_test.sh` y `tests/verify_pipeline_test.sh`.

### Cambiado
- `skills/test-strategy/SKILL.md`: agregada sección "Rigor anti-slop" enlazando los nuevos skills y actualizadas fechas `updated`/`review-by`.
- `README.md`: agregados los 7 skills, el agente `falsifier.md`, `verify-pipeline.conf` y la sección "Verificación anti-slop".
- `.github/workflows/skills-health.yml`: agregado paso "Probar scripts anti-slop" en el job `validate`.
- `CATALOG.md` regenerado.

## 2026-12-01 — Skill opencode (delegación escalonada por modelos)

### Agregado
- `skills/opencode`: delegar tareas acotadas a OpenCode CLI (`opencode` v2.4.3) usando una escalera de 4 niveles para reducir consumo de cuota (`fast`: `opencode-go/deepseek-v4.1-flash`, `mid`: `opencode-go/kimi-k3`, `heavy`: `opencode-go/gpt-6-luna` / `heavy-alt`: `opencode-go/kimi-k3.1-pro`, `free`: `opencode/deepseek-v4.1-flash-free`).
  - `scripts/opencode-run.sh`: wrapper obligatorio con resolución de `--tier`, soporte de `--dir`, `--archived` por defecto para ejecuciones automatizadas, `timeout` duro (`OPENCODE_HARD_TIMEOUT`, 600 s por defecto), guardia anti-recursión (`DELEGATION_DEPTH`, salida 67), exigencia de worktree (`-w`) cuando se usa `--auto`, reutilización de servidor (`OPENCODE_SERVER`), gate determinista opcional (`--gate`, salida 68 si falla) y detección de modelos bloqueados por región (código de salida 66, documentando el bloqueo geográfico de `beam-free`).
- `tests/opencode_run_test.sh`: pruebas unitarias sin red del wrapper con un binario `opencode` simulado (`OPENCODE_TEST_FAST=1` omite el caso de timeout de 11 s).

### Cambiado
- `CATALOG.md` regenerado.

## 2026-11-17 — Instrucciones compartidas para agentes

### Agregado
- `AGENTS.md`: reglas del repo y verificación previa a dar algo por terminado, en una única fuente para cualquier agente. Antigravity CLI (`agy`) lo carga directamente; se verificó que lee el archivo.
- `CLAUDE.md`: solo importa `@AGENTS.md`, para que Claude Code use las mismas reglas sin duplicarlas.

## 2026-11-17 — Skill agy (delegación a Antigravity CLI)

### Agregado
- `skills/agy`: delegar tareas acotadas a Antigravity CLI (`agy` 1.5.9) y revisar el resultado con `git diff`. Antes era una skill local en `~/.claude/skills/agy`; ahora vive en el repo y `install.sh` la enlaza.
  - `scripts/agy-run.sh`: wrapper obligatorio. Corta con código 64 si falta `GEMINI_API_KEY` o si `settings.json` no tiene `"modelProvider": "gemini"`, porque orquestar `agy` con el login personal de Google puede violar los términos de Antigravity. Si el usuario exporta `AGY_ALLOW_OAUTH=1`, acepta ese riesgo: el wrapper corre con la suscripción personal y muestra una advertencia en stderr.
  - Envuelve cada llamada en `timeout` (`AGY_HARD_TIMEOUT`, 900 s por defecto). Agrega `--print-timeout` 30 s más corto si no se pasa uno, porque `agy -p` espera indefinidamente por defecto y puede colgarse sin TTY (antigravity-cli#318).
  - Sale con 65 cuando `agy` en modo headless rechaza solo un permiso de herramienta. En ese caso `agy` 1.5.9 escribe `jetski: no output produced` en stderr y sale con 0. La skill documenta la sintaxis de las reglas: `mcp(<server>/<tool>)` o `mcp(<server>/*)`; `mcp(<server>)` sin herramienta no coincide.
  - Documenta que el ID del modelo ya incluye el esfuerzo: `gemini-3.8-flash-medium` con `--effort low` sale con 1.
  - Contrato de prompt: se pasan rutas en vez de código pegado y `agy` responde con un resumen de 10 líneas como máximo. Cada tarea en paralelo usa su propia worktree. `--dangerously-skip-permissions` solo se permite en worktrees desechables, junto con `--sandbox`.
- `tests/agy_run_test.sh`: pruebas del wrapper con un `agy` simulado, sin red (`bash tests/agy_run_test.sh`; `AGY_TEST_FAST=1` omite el caso de cuelgue de unos 61 s).

### Cambiado
- `CATALOG.md` regenerado.

## 2026-11-08 — Reconocimiento de ai-first-security-auditor sin falsos "limpio"

### Corregido
- `standalone/ai-first-security-auditor/scripts/recon_audit.sh`:
  - Con un destino inexistente informaba los 6 chequeos como limpios y salía con 0. Ahora sale con 2 y lo explica en stderr.
  - Si `grep` fallaba (por ejemplo, un archivo sin permiso de lectura), el chequeo se mostraba como limpio. Ahora se marca con `[!]`, muestra el error y el escaneo sale con 2.
  - El patrón de SQL armado con template literals (``query(`... ${x}`)``) nunca coincidía, porque `$` llegaba a `grep` como ancla de fin de línea. Ahora detecta esos casos.

### Agregado
- `tests/recon_audit_test.sh`: pruebas sin dependencias de los casos anteriores y del comportamiento que ya existía (`bash tests/recon_audit_test.sh`).
- `.github/workflows/skills-health.yml`: el job `validate` corre esas pruebas en cada push y PR.

## 2026-11-08 — Skill adb-device-testing

### Agregado
- `skills/adb-device-testing`: probar y medir una app web local en un Android conectado por USB. Sale de una sesión real de pruebas en un nubia Z2464N (Android 15, Chrome 137) y se validó contra ese teléfono.
  - `scripts/adb-phone.sh`: `find|devices|info|cdp|wake|up|open|await|shot|stop|down`. Reinicia el servidor adb si no aparece el dispositivo, exige pantalla encendida y sin bloqueo (nunca intenta saltar un PIN) y restaura al final `stay_on_while_plugged_in` y los túneles.
  - `scripts/cdp.mjs`: cliente mínimo de DevTools (Node 22 o superior): `targets|go|eval|shot|console|close`. Captura `console.*` y excepciones de la página del teléfono, que `logcat` no muestra.
  - `scripts/perf_listener.py` y `assets/fps-probe.html`: camino que no depende de CDP; la página mide con `requestAnimationFrame` y reporta por `adb reverse`.
  - `references/perf-probe.md` y `references/troubleshooting.md`: criterios para descartar corridas inválidas y tabla de fallas reales (pestaña pausada con la pantalla apagada, `/json/new` con 500, `ERR_UNSAFE_PORT`, HTTPS autofirmado rechazado, falso negativo de `grep -q` con `pipefail`).

## 2026-11-07 — Packs por stack: Supabase, Netlify, Vercel/React

### Agregado
- Submódulos con skills oficiales, **solo para proyectos que usan esa herramienta**:
  - `external/supabase-agent-skills` (MIT, v0.1.2, `c9be0e9`): stack `supabase`.
  - `external/netlify-context-and-tools` (MIT, `c7ef213`): stack `netlify`, 3 de 16 skills (sin `netlify-database`, que compite con Supabase).
  - `external/vercel-agent-skills` (MIT, `1a2c79d`): stack `react` y stack `vercel`.
- `install.sh --stack auto|<lista>`, `--list-stacks`, `--with-base`: con `--project --stack` instala solo los packs del proyecto (detectados por archivos de configuración y dependencias) y descarga solo los submódulos necesarios.
- `.gitmodules`: clave `toolkit-skills` (qué skill y para qué stack) y `shallow = true`.
- `github/awesome-copilot` en el catálogo como referencia (no se integra).

### Cambiado
- El validador entiende `toolkit-skills`, falla si upstream renombra un skill declarado y trata como aviso (no error) un `name` upstream que no coincide con su carpeta.
- `CATALOG.md` muestra el stack de cada skill de `external/`.

## 2026-11-07 — Cloudflare security-audit como submódulo

### Agregado
- `external/cloudflare-security-audit`: submódulo git de [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill) (MIT), rama `main`, fijado en `c1c8a8c` (2026-09-14). Aporta el skill `security-audit`.
- `.github/dependabot.yml`: PR mensual cuando un submódulo de `external/` tiene cambios upstream.
- `scripts/toolkit.py external`: dice si cada submódulo está al día o cuántos commits va atrasado. `validate` ahora revisa los submódulos (spec, entrada en el catálogo, commit fijado vs. catálogo).

### Cambiado
- `install.sh`: enlaza los skills de `external/`, descarga los submódulos que falten (`--no-external` para omitirlos).
- CI clona con submódulos; el reporte mensual incluye los submódulos atrasados.
- README: instalación con `git clone --recurse-submodules` y cómo actualizar.

## 2026-11-07 — Reestructuración, fechas y comunidad

### Agregado
- Fechas de vigencia en todos los skills (`metadata.added/updated/review-by/volatility/status/lang/origin`), `CATALOG.md` generado y `docs/maintenance.md` con la política de revisión.
- `scripts/toolkit.py` (`validate`, `catalog`): valida el spec agentskills.io, fechas, archivos referenciados, `SOURCE.md` de vendor/ y el catálogo; reporta lo vencido.
- Workflow `skills-health`: valida en push/PR y abre un issue mensual con lo vencido.
- Skills propios desde la cuenta de claude.ai: `project-inception` (incompleto: falta `references/templates.md`), `deployment-cost-expert` (precios movidos a `references/pricing-snapshot.md` con fecha por fila), `executive-summary-cloud`.
- `vendor/` con copias fijadas a commit: `systematic-debugging`, `verification-before-completion`, `test-driven-development` (obra/superpowers v7.0.2, MIT), `webapp-testing` (anthropics/skills, Apache-2.0), `design-doc-mermaid` (SpillwaveSolutions, MIT; versión completa con guías y scripts).
- `catalog/community.yaml`: Superpowers, anthropics/skills, Trail of Bits (solo enlace, CC-BY-SA), design-doc-mermaid, y como candidatos supabase/agent-skills y vercel-labs/agent-skills.

### Cambiado
- `ai-first-security-auditor/` → `standalone/ai-first-security-auditor/`.
- `ai-usage-report` fusionado con `ai-usage-reporter` (claude.ai): modos manual/conversación/mixto, formato compacto alternativo, campo de validación, resumen de sesión; se elimina la llamada a la API con un ID de modelo fijo (se delega a `usage-extractor`).
- `install.sh`: instala también `vendor/` (`--no-vendor` para omitirlo), `--dry-run`, y ya **no sobreescribe** destinos existentes (antes usaba `ln -sfn`), alineado con `docs/agent-installation-spec.md`.
- `deployment-cost-expert`: corregidos datos obsoletos verificados el 2026-11-07 (Fly.io y PlanetScale sin plan gratis; Hetzner CX22→CX23 y dos subidas en 2026; planes actuales de Railway) y la regla de latencia para Latinoamérica.

## 2026-10-22
- `secure-ssh-tunnels` y `inference-security-hardening` (antes `ai-security-hardening`).

## 2026-10-15
- `docs/agent-installation-spec.md`: instalación nativa multi-agente (matriz Gentle-AI).

## 2026-10-13 / 2026-10-14
- `ai-first-security-auditor` con script de reconocimiento y patrones de remediación.

## 2026-07-01
- Versión inicial: 7 skills (code-review, test-strategy, commit-and-pr, tech-docs, clean-architecture, ddd-patterns, ai-usage-report) y 4 subagentes de Claude Code.
