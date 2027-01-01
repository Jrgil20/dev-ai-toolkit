# dev-ai-toolkit

<!-- animated-readme:start -->
<picture>
  <source media="(max-width: 600px)" srcset="./assets/readme/hero-mobile.svg" />
  <img src="./assets/readme/hero.svg" width="100%" alt="dev-ai-toolkit: Skills y subagentes en un solo repositorio que comparten Claude Code, Cursor, OpenCode y otras herramientas." />
</picture>
<!-- animated-readme:end -->

Base personal de **skills** (portables) y **subagentes** (adaptadores por herramienta) para desarrollo de software. El repositorio es la única fuente de verdad; las herramientas (Claude Code, claude.ai, Cursor, Antigravity, OpenCode...) consumen desde aquí.

📋 **[CATALOG.md](CATALOG.md)** — inventario completo con fechas y estado de vigencia (✅ vigente · ⚠️ por vencer · ⛔ vencido · 🚧 incompleto).

## Colaborar

¿Encontraste un error o tienes una idea? Díselo a tu agente:

> quiero colaborar con dev-ai-toolkit

El skill [`toolkit-contribute`](skills/toolkit-contribute/SKILL.md) hace las preguntas necesarias, oculta secretos y datos personales, te muestra el texto exacto y solo lo envía si lo apruebas. También puedes usar los [formularios de issue](https://github.com/Jrgil20/dev-ai-toolkit/issues/new/choose). Reglas en [CONTRIBUTING.md](CONTRIBUTING.md); vulnerabilidades, en privado según [SECURITY.md](SECURITY.md).

## Filosofía

<!-- animated-readme:start flow -->
<picture>
  <source media="(max-width: 600px)" srcset="./assets/readme/flow-mobile.svg" />
  <img src="./assets/readme/flow.svg" width="100%" alt="Skill → Fecha → Validación → Instalación → Tu agente" />
</picture>
<!-- animated-readme:end flow -->

1. **Skills como ciudadanos de primera clase.** Siguen el estándar [Agent Skills](https://agentskills.io/specification) (`SKILL.md` con frontmatter `name` + `description`), portable entre herramientas. Contienen el *conocimiento y los procedimientos*; nunca dependen de una herramienta.
2. **Subagentes como adaptadores.** Viven en `adapters/claude-code/` porque su formato (campos `tools`, `model`, `skills`) es específico de Claude Code. Si otra herramienta soporta agentes, se agrega `adapters/<tool>/` sin tocar los skills.
3. **Determinismo.** Cada skill define proceso paso a paso, criterios de decisión en orden fijo y plantillas de salida exactas.
4. **Todo tiene fecha.** Cada skill registra cuándo entró, cuándo cambió y hasta cuándo es confiable (`review-by`). Lo vencido se detecta automáticamente. Ver [docs/maintenance.md](docs/maintenance.md).
5. **Terceros con trazabilidad.** Lo de la comunidad entra de tres formas: como **submódulo git** que sigue al upstream (`external/`), como copia fijada a un commit (`vendor/`, solo si la licencia lo permite) o como simple enlace en el catálogo. Todo con su fecha de verificación.
6. **Confirmación antes de ejecutar.** Una ambigüedad que cambia arquitectura, alcance, costo o resultado se resuelve con una pregunta, no con una suposición ejecutada. Contrato portable en [`docs/confirmation-gate.md`](docs/confirmation-gate.md).

## Estructura

```
dev-ai-toolkit/
├── README.md · CATALOG.md (generado) · CHANGELOG.md · LICENSE
├── CONTRIBUTING.md · SECURITY.md    # cómo colaborar y cómo reportar vulnerabilidades
├── install.sh                       # symlinks → ~/.claude/ (o ./.claude con --project)
├── verify-pipeline.conf             # pipeline anti-slop dogfooding de este repositorio
├── scripts/
│   ├── toolkit.py                   # validate (spec + fechas + vencidos) · catalog · external
│   ├── skill_lint.py                # linter de diseño de skills propios
│   ├── eval_kit.py                  # valida evals y genera hojas de ejecución
│   ├── skill_usage.py               # telemetría local de invocaciones (fuera del repo)
│   └── contribution_intake.py       # CI: etiqueta issues y exige issue aceptado en PR externos
├── .github/workflows/skills-health.yml  # valida en PR + issue mensual con lo vencido/atrasado
├── .github/workflows/contribution-intake.yml  # recepción de issues y PR externos (formularios en ISSUE_TEMPLATE/)
├── .github/dependabot.yml           # PR mensual si un submódulo de external/ tiene cambios
├── docs/
│   ├── maintenance.md               # política de fechas, revisión y re-sync de vendor/
│   ├── agent-installation-spec.md   # instalación nativa en 14+ agentes (matriz Gentle-AI)
│   ├── confirmation-gate.md         # contrato portable: preguntar si la ambigüedad cambia alcance, costo o resultado
│   ├── skill-design-rules.md        # criterios manuales de diseño de skills propios
│   ├── usage-telemetry.md           # hook de telemetría local de uso (sin prompts ni contenido)
│   └── audits/                      # informes de auditoría con modelo y fecha (p. ej. 2026-12-28, Claude Opus 5.6)
├── catalog/
│   ├── agents.yaml                  # fechas y hash de los subagentes (lo escribe toolkit.py catalog)
│   ├── community.yaml               # paquetes de la comunidad: commit, fecha verificada, instalación
│   └── frontend-anti-slop.yaml      # recursos anti-slop UI: solo metadata, instalación bajo demanda
├── evals/                           # casos de activación + prompts reales por skill
├── papercuts/                       # reportes de fricción agrupados por skill
├── tests/                           # suites bash (scripts, válvulas, instalador); todas corren en CI
├── odd/                             # tareas ODD y bitácoras de trabajo
├── skills/                          # PROPIOS — se instalan con install.sh
│   ├── code-review/ · test-strategy/ · commit-and-pr/ · tech-docs/
│   ├── clean-architecture/ · ddd-patterns/          (+ references/ bajo demanda)
│   ├── ai-usage-report/                              (+ references/examples-and-checklist.md)
│   ├── adb-device-testing/           # probar y medir una app web en un Android por USB (scripts/ + references/ + assets/)
│   ├── blackbox-telemetry/           # telemetría local de blackboxd (CPU/RAM/load/disco a 1 Hz) por MCP o HTTP (references/)
│   ├── inference-security-hardening/ · secure-ssh-tunnels/
│   ├── agy/                          # delegar a Antigravity CLI en modo API key (scripts/agy-run.sh)
│   ├── opencode/                     # delegar a OpenCode CLI con escalera de 4 tiers (scripts/opencode-run.sh)
│   ├── cli-anything/                 # usar/generar CLIs agent-native con CLI-Anything (instalación bajo demanda)
│   ├── file-organization/            # organizar y limpiar archivos con auditoría, dedup y verificación
│   ├── pic-lab-sim/                  # simular prácticas PIC (gputils/SDCC) y armar el informe (references/)
│   ├── qlora-fine-tuning-guardrails/ # QLoRA/LoRA sin colapso de dataset sintético y sizing de contexto (assets/)
│   ├── autonomy-tiers/               # tiers de autonomía L0–L9, perfiles P0–P3 y carril de modelos (references/)
│   ├── anti-fraud-design/           # diseño/revisión antifraude para productos públicos: garantías, holds, confianza, pagos, custodia (references/ + evals/)
│   ├── project-inception/            # ideación → documentación fundacional (references/templates.md)
│   ├── deployment-cost-expert/      # precios en references/pricing-snapshot.md (fecha por fila)
│   ├── executive-summary-cloud/
│   ├── anti-slop-pipeline/          # marco y runner de verificación en 4 capas (scripts/verify-pipeline.sh)
│   ├── frontend-anti-slop-audit/    # auditoría frontend/UX anti-slop en 5 pilares (hit targets, skeletons, resiliencia, a11y, microcopy)
│   ├── architecture-fitness-functions/ # reglas Semgrep, dependency-cruiser e import-linter (Capa 1)
│   ├── adversarial-verification/    # separación de contexto + bloqueo de oráculos (scripts/oracle-lock.sh)
│   ├── property-based-testing/      # PBT sobre invariantes: fast-check, Hypothesis, proptest (Capa 3)
│   ├── mutation-testing/            # mutación incremental + reporte de sobrevivientes (Capa 3)
│   ├── real-integration-testing/    # cero mocks por defecto, Testcontainers y mock-audit.sh (Capa 4)
│   ├── verification-metrics/        # 4 métricas empíricas: catch-rate.sh y rework-rate.sh
│   ├── log-papercut/                 # registra fricción de herramientas (scripts/papercut.sh)
│   ├── reference-patterns/           # 10 técnicas de Google, Go, Tailscale, VS Code… por síntoma, con esfuerzo, riesgo y código probado (references/ + assets/)
│   ├── oss-contribution-kit/         # añadir a tus proyectos badges, formularios y reglas para colaborar (scripts/contribution_kit.py)
│   └── toolkit-contribute/           # enviar errores y mejoras a este repo, saneados y con aprobación (scripts/contribute.py)
├── standalone/                      # PROPIOS autocontenidos — se instalan aparte
│   └── ai-first-security-auditor/   # auditoría + remediación (scripts/ + references/)
├── external/                        # TERCEROS como submódulos git (siguen la rama upstream)
│   ├── cloudflare-security-audit/   # general: security-audit (Cloudflare)
│   ├── supabase-agent-skills/       # pack stack supabase: supabase, supabase-postgres-best-practices
│   ├── netlify-context-and-tools/   # pack stack netlify: netlify-deploy, -functions, -config
│   └── vercel-agent-skills/         # pack stack react: react-best-practices, web-design-guidelines · stack vercel: deploy-to-vercel
├── vendor/                          # TERCEROS copiados sin modificar (SOURCE.md + licencia)
│   ├── systematic-debugging/ · verification-before-completion/ · test-driven-development/   # obra/superpowers (MIT)
│   ├── webapp-testing/              # anthropics/skills (Apache-2.0)
│   └── design-doc-mermaid/          # SpillwaveSolutions (MIT)
└── adapters/claude-code/agents/
    ├── code-reviewer.md             # read-only · precarga code-review + clean-architecture
    ├── test-runner.md               # Bash · model: haiku · resumen compacto
    ├── arch-auditor.md              # read-only · precarga clean-architecture + ddd-patterns
    ├── usage-extractor.md           # model: haiku · precarga ai-usage-report
    └── falsifier.md                 # verificador adversarial en contexto limpio · adversarial-verification + PBT
```

## Verificación anti-slop

Marco determinista y adversarial en **4 capas (*cheapest-first*)** para mantener velocidad de generación sin caer en *AI slop*. Punto de entrada: [`skills/anti-slop-pipeline/SKILL.md`](skills/anti-slop-pipeline/SKILL.md) (y [`verify-pipeline.conf`](verify-pipeline.conf) para este mismo repositorio):

| Capa | Enfoque | Skills |
|---|---|---|
| **1. Estática y Arquitectura** | Tipos, límites de capas, reglas Semgrep, integridad de `.oracle-lock` | `architecture-fitness-functions`, `adversarial-verification` |
| **2. Revisión IA con Grafo** | Revisión estructurada e impacto en *callers* fuera del diff | `code-review`, `anti-slop-pipeline` |
| **3. Rigor de Comportamiento** | Invariantes (PBT) y *mutation testing* incremental sobre el diff | `property-based-testing`, `mutation-testing` |
| **4. Runtime / Integración** | Cero mocks por defecto, Testcontainers y contract testing | `real-integration-testing` |
| **Transversal** | Separación de contexto (agente `falsifier`), auditoría frontend/UX y 4 métricas empíricas | `adversarial-verification`, `frontend-anti-slop-audit`, `verification-metrics` |

```bash
bash skills/anti-slop-pipeline/scripts/verify-pipeline.sh
```

## Calidad de skills

Cuatro señales deterministas para que un skill no se degrade en silencio. Salvo el circuito local (`run`, manual y opt-in), ninguna llama a un modelo ni usa red: el juicio queda para quien ejecuta la eval.

| Herramienta | Comando | Qué responde |
|---|---|---|
| Linter de diseño | `python3 scripts/skill_lint.py [--strict]` | ¿La `description` dispara?, ¿tiene recuperación de errores y límites?, ¿embebe un `.mcp.json`?, ¿se pueden ejecutar sus comandos con `SKILL_DIR`? |
| Evals | `python3 scripts/eval_kit.py validate --strict` · `sheet <skill>` | ¿Se activa con las frases correctas y no con las adyacentes? ¿Qué prompts reales lo prueban? |
| Uso local | `python3 scripts/skill_usage.py report` | ¿Qué skills se usan, cuáles nunca y cuáles son candidatos a retiro? |
| Papercuts | `skills/log-papercut` | ¿Dónde falló una herramienta y qué la arreglaría? |

- El linter aplica solo a skills propios (`skills/`, `standalone/`); no toca `vendor/` ni `external/`. Reglas y criterios manuales en [`docs/skill-design-rules.md`](docs/skill-design-rules.md).
- Protocolo de evals en [`evals/README.md`](evals/README.md): 5 % golden con mocks, 80 % prompts reales graduados por trayectoria, 15 % juicio del autor, más ablación con y sin skill.
- La telemetría guarda solo `{fecha, skill, disparo, agente, commit}` en `$XDG_STATE_HOME/dev-ai-toolkit/usage.jsonl`; nunca prompts ni archivos. Hook en [`docs/usage-telemetry.md`](docs/usage-telemetry.md).
- Los papercuts se versionan en [`papercuts/`](papercuts/README.md), agrupados por skill; el loop de triage está en ese README.

## Anti-slop de interfaz (frontend/UI, bajo demanda)

Además del skill propio [`skills/frontend-anti-slop-audit/SKILL.md`](skills/frontend-anti-slop-audit/SKILL.md) (instalado por defecto para auditar UX, estados de carga, resiliencia, accesibilidad y microcopy en PRs brownfield), existe un catálogo de recursos externos para UI registrado **solo como metadata**: `install.sh` no los instala, clona ni enlaza. Se activan cuando un proyecto o tarea concreta lo requiere (*Lazy Install*) y **nunca se combinan dos skills generativas de diseño en la misma sesión**; sus reglas estéticas chocan y desperdician contexto.

| Capa | Recursos | Uso |
|---|---|---|
| 1. Especificación declarativa | `awesome-design-md`, `official-design-md` | Anclar `DESIGN.md` (tokens, tipografía, Do/Don't) antes de generar. |
| 2. Auditoría y detección | `impeccable`, `hallmark`, `opencode-power-pack/ai-slop` | Brownfield: auditar, refactorizar y pulir; sin Chromium si no hace falta. |
| 3. Generación | `ui-ux-pro-max-skill`, `taste-skill`, `taste-skill-classics` | Greenfield: elegir **una** y fijar la dirección de arte. |
| Referencia | `Anti-Slop-FrontEnd` | Solo extraer checklists; no instalar el bloque completo. |

Registro completo (propósito, comando de instalación bajo demanda, dependencias, disparadores y exclusiones) en [`CATALOG.md`](CATALOG.md#recursos-externos-anti-ai-slop-para-frontendui-bajo-demanda) y su fuente [`catalog/frontend-anti-slop.yaml`](catalog/frontend-anti-slop.yaml). `python3 scripts/toolkit.py external` compara el commit fijado de cada recurso con el HEAD upstream vía `git ls-remote`, sin clonar; el chequeo mensual lo incluye en el issue `stale-skills`.

**Jerarquía obligatoria:** Funcionalidad > Seguridad > Respetar UI/Design System existente > Estética anti-slop.

## Fechas y obsolescencia

Cada `SKILL.md` propio lleva en su frontmatter (campo `metadata` del spec):

```yaml
metadata:
  added: "2026-07-01"        # entró al repo
  updated: "2026-11-07"      # último cambio de contenido
  review-by: "2027-05-07"    # hasta cuándo se considera confiable
  volatility: "tooling"      # conceptual 12m · tooling 6m · pricing 3m
  status: "active"           # active | incomplete | deprecated
  lang: "es"
  origin: "own"
```

```bash
pip install pyyaml
python3 scripts/toolkit.py validate     # errores + vencidos + por vencer
python3 scripts/toolkit.py catalog      # regenera CATALOG.md
python3 scripts/toolkit.py external     # ¿los submódulos de external/ están al día con upstream?
```

Las copias de `vendor/` registran su origen en `SOURCE.md` (repo, commit, fecha, licencia, `review-by`); los submódulos de `external/` y los paquetes enlazados, en `catalog/community.yaml`. El día 1 de cada mes, GitHub Actions abre un issue `stale-skills` si algo venció.

## Skills de la comunidad

| Paquete | Cómo se incorpora | Por qué |
|---|---|---|
| [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill) | **Submódulo** en `external/` (se actualiza con Cloudflare) | Auditoría de seguridad multi-fase con hallazgos verificados por un agente independiente |
| [supabase/agent-skills](https://github.com/supabase/agent-skills) | **Pack por stack** (`supabase`), submódulo | Solo para proyectos con Supabase: Auth, RLS, migraciones, Edge Functions, pg_cron |
| [netlify/context-and-tools](https://github.com/netlify/context-and-tools) | **Pack por stack** (`netlify`), submódulo, 3 de 16 skills | Solo para proyectos en Netlify: deploy, functions, netlify.toml |
| [vercel-labs/agent-skills](https://github.com/vercel-labs/agent-skills) | **Pack por stack** (`react`, `vercel`), submódulo | Solo para proyectos React/Next.js o desplegados en Vercel |
| [github/awesome-copilot](https://github.com/github/awesome-copilot) | Solo referencia | Catálogo de ~457 skills para explorar; calidad variable |
| [obra/superpowers](https://github.com/obra/superpowers) | 3 skills en `vendor/` + plugin completo opcional | Debugging por causa raíz, TDD estricto, verificación antes de declarar "listo" |
| [anthropics/skills](https://github.com/anthropics/skills) | `webapp-testing` en `vendor/`; resto vía plugin | skill-creator, mcp-builder, pruebas web con Playwright |
| [trailofbits/skills](https://github.com/trailofbits/skills) | Solo enlace (CC-BY-SA-4.0) | insecure-defaults, supply-chain, differential-review, static-analysis |
| [SpillwaveSolutions/design-doc-mermaid](https://github.com/SpillwaveSolutions/design-doc-mermaid) | Completo en `vendor/` | Diagramas Mermaid y design docs desde código |
| [HKUDS/CLI-Anything](https://github.com/HKUDS/CLI-Anything) | Enlace bajo demanda (`cli-anything-hub`) | CLIs agent-native para software de escritorio e interno; skill propio `cli-anything` |

Comandos de instalación y commits verificados en [catalog/community.yaml](catalog/community.yaml).

## Auditoría

- **2026-12-28 — Auditoría integral con Claude Opus 5.6 (Perplexity Computer, modo Standard).** Alcance: `main` en `43ae1e6`. Resultado: 0 críticos, 9 altos, 34 medios, 31 bajos; informe en [`docs/audits/2026-12-28-auditoria-claude-opus-5.6.md`](docs/audits/2026-12-28-auditoria-claude-opus-5.6.md). Las correcciones aplicadas están en `CHANGELOG.md` (commit `6cbe7ce`).

## Diseño de ahorro de tokens

1. **Divulgación progresiva (skills).** Solo la `description` está siempre en contexto. El cuerpo del `SKILL.md` se carga al activarse y `references/` solo cuando hace falta. Por eso los checklists largos viven en `references/`.
2. **Aislamiento de contexto (subagentes).** Las tareas ruidosas (leer 30 archivos, la salida cruda de una suite de tests, un transcript largo) ocurren dentro del subagente; la sesión principal recibe solo el reporte final.
3. **Modelo económico para ejecución mecánica.** `test-runner` y `usage-extractor` declaran `model: haiku`; `code-reviewer` y `arch-auditor` usan `model: inherit` porque el juicio sí importa.
4. **Herramientas restringidas.** Los agentes de solo lectura declaran `tools: Read, Grep, Glob`.

## Instalación

> Requisitos de los scripts: Bash 4+ y coreutils (`timeout`, `mktemp`). En macOS: `brew install bash coreutils` y usar `gtimeout`/el bash de Homebrew; los tests corren en Linux.

### Claude Code (Linux / macOS)

```bash
# --recurse-submodules descarga también los skills de external/ (p. ej. el de Cloudflare)
git clone --recurse-submodules https://github.com/Jrgil20/dev-ai-toolkit ~/dev-ai-toolkit
cd ~/dev-ai-toolkit && ./install.sh          # nivel usuario: skills/ + vendor/ + external/ + agentes
./install.sh --project                       # dentro de un proyecto
./install.sh --no-vendor --no-external       # solo lo propio
./install.sh --dry-run                       # ver qué haría
```

Si ya clonaste sin `--recurse-submodules`, no pasa nada: `install.sh` descarga los submódulos que falten (o hazlo a mano con `git submodule update --init`).

### Packs por stack (Supabase, Netlify, Vercel, React)

Los skills oficiales de Supabase, Netlify y Vercel **solo sirven en proyectos que usan esas herramientas**, así que **no** se instalan con `./install.sh` a secas (cargarían descripciones inútiles en cada sesión). Se instalan por proyecto:

```bash
cd ~/proyectos/mi-saas
~/dev-ai-toolkit/install.sh --project --stack auto        # detecta el stack y enlaza solo esos packs en ./.claude/skills
~/dev-ai-toolkit/install.sh --project --stack supabase    # o elegirlos a mano: supabase, netlify, vercel, react
~/dev-ai-toolkit/install.sh --list-stacks                 # qué trae cada pack
```

| Stack | Skills | `--stack auto` lo detecta por |
|---|---|---|
| `supabase` | `supabase`, `supabase-postgres-best-practices` | `supabase/config.toml`, `@supabase/*` en package.json, `supabase` en requirements.txt/pyproject.toml |
| `netlify` | `netlify-deploy`, `netlify-functions`, `netlify-config` | `netlify.toml`, `.netlify/`, `netlify-cli`/`@netlify/*` en package.json |
| `vercel` | `deploy-to-vercel` | `vercel.json`, `.vercel/`, `vercel` en package.json |
| `react` | `vercel-react-best-practices`, `web-design-guidelines` | `react` en package.json |

Con `--project --stack`, al proyecto solo van los packs: lo general (tus skills, vendor/, Cloudflare, agentes) ya vive en `~/.claude` y así no aparece duplicado (`--with-base` lo incluye igual). Solo se descargan los submódulos que el pack necesita. Los enlaces apuntan a tu clon local, así que agrega `.claude/skills/` al `.gitignore` del proyecto si no quieres commitearlos.

**Actualizar:**

```bash
git pull --recurse-submodules                # lo propio + la versión de external/ fijada en este repo
git submodule update --remote                # traer lo último de Cloudflare (y otros upstream) ya mismo
```

Lo normal es lo primero: cada mes Dependabot abre un PR que mueve los submódulos al último commit upstream, lo revisas, lo mergeas y te llega con `git pull --recurse-submodules`. `python3 scripts/toolkit.py external` dice si algún submódulo va atrasado.

Los symlinks apuntan al repo: `git pull` propaga cambios sin reinstalar. Si ya existe un skill con el mismo nombre, se omite con `[WARN]` (nunca se sobreescribe). Verifica con `/skills` y `/agents`. Los skills de `standalone/` se instalan aparte (ver su README).

### Otros agentes (Cursor, Antigravity, OpenCode, Gemini CLI...)

Ver [docs/agent-installation-spec.md](docs/agent-installation-spec.md): matriz de rutas por agente y protocolo de symlinks. Para comunicación bidireccional entre agentes en dos máquinas locales sobre WireGuard, ver [docs/agent-bridge.md](docs/agent-bridge.md).

### claude.ai

Sube la carpeta del skill en Configuración → Capacidades. Los subagentes no aplican ahí.

## Uso típico

| Situación | Qué se activa |
|---|---|
| "revisa el diff del feature X" | subagente `code-reviewer` (precarga los skills; entrega el diff en el prompt: es read-only y no tiene Bash) |
| "corre los tests y dime qué falla" | subagente `test-runner` |
| "¿esto va en domain o application?" | `clean-architecture` |
| "audita la arquitectura del repo" | subagente `arch-auditor` |
| "prepara el commit y el PR" | `commit-and-pr` |
| "genera el reporte ai-usage de esta sesión" | `ai-usage-report` (+ `usage-extractor` si el transcript es largo) |
| "tengo una idea para una app" | `project-inception` |
| "¿dónde despliego y cuánto cuesta?" | `deployment-cost-expert` (verifica precios con fecha) |
| "resume este informe del laboratorio de nube" | `executive-summary-cloud` |
| "este test falla y no sé por qué" | `systematic-debugging` → `test-driven-development` → `verification-before-completion` |
| "prueba la app local en el navegador" | `webapp-testing` |
| "haz el diagrama de secuencia de este flujo" | `design-doc-mermaid` |
| "prueba en el teléfono", "mide los fps en el celular" | `adb-device-testing` |
| "audita la seguridad del servidor de inferencia/VLM" | `inference-security-hardening` |
| "configura un túnel SSH para la GPU/cámara" | `secure-ssh-tunnels` |
| "delega esto a Antigravity", "pídele a agy que…" | `agy` (exige modo API key de Gemini) |
| "audita la seguridad de este MVP hecho con IA" | `standalone/ai-first-security-auditor` |
| "haz una auditoría de seguridad completa de este repo" / "¿este endpoint es explotable?" | `security-audit` (Cloudflare, `external/`) |
| "la política RLS no deja leer a este tenant" (proyecto con Supabase) | `supabase` (pack `supabase`) |
| "agrega una función serverless y redirecciones" (proyecto en Netlify) | `netlify-functions`, `netlify-config` (pack `netlify`) |
| "este componente re-renderiza demasiado" (proyecto React) | `vercel-react-best-practices` (pack `react`) |
| "¿cómo lo haría un ingeniero de Google?", "que no devuelva vacío cuando falla", "cola por clave" | `reference-patterns` (síntoma → ficha → un solo cambio) |
| "esta herramienta no hace lo que dice su ayuda", "esto me hizo perder media hora" | `log-papercut` (reporte en `papercuts/<skill>/`) |
| "quiero colaborar con el toolkit", "encontré un error en el toolkit" | `toolkit-contribute` (borrador saneado → apruebas → issue) |
| "pon el badge de danos una estrella", "quiero que ayuden a probar mi proyecto" | `oss-contribution-kit` (tú eliges qué pedir → vista previa → aplicar) |

Para forzar un skill en Claude Code: `/code-review`, `/test-strategy`, etc. Para forzar un agente: `@code-reviewer revisa los cambios de auth`.

## Agregar un skill propio

1. `mkdir skills/<nombre>` y crea `SKILL.md` con `name` (igual a la carpeta), `description` y el bloque `metadata` de arriba.
2. La `description` decide el auto-disparo: incluye qué hace **y** las frases del usuario que deben activarlo; declara también cuándo **no** usarlo.
3. Cuerpo < 100 líneas; lo extenso va a `references/` con instrucción explícita de cuándo leerlo. Datos que caducan (precios, versiones) van en un archivo de referencia con fecha por fila.
4. `python3 scripts/toolkit.py validate`.
5. `python3 scripts/skill_lint.py --skill <nombre> --strict` (sin avisos).
6. Copia `evals/_template/` a `evals/<nombre>/`: ≥3 frases que deben activarlo, ≥2 adyacentes que no, y ≥2 prompts reales con resultado esperado. Luego `python3 scripts/eval_kit.py validate --strict`.
7. `python3 scripts/toolkit.py catalog`.
8. `./install.sh` (crea el symlink faltante), pruébalo con 2-3 prompts reales y confirma con `python3 scripts/skill_usage.py report`.

## Convenciones de frontmatter

- Skills: `name`, `description` (estándar), `metadata` (fechas, todas las claves como strings). Opcionales del spec: `license`, `compatibility`, `allowed-tools`. En Claude Code: `disable-model-invocation: true` para skills con efectos secundarios que solo deban dispararse a mano.
- Agentes (Claude Code): `name`, `description`, `tools`, `model` (`haiku`/`inherit`), `skills` (precargados). Sus fechas viven en `catalog/agents.yaml`, que mantiene `toolkit.py catalog`.

Documentación oficial: https://code.claude.com/docs/en/features-overview · https://agentskills.io/specification

## Licencia

El contenido propio se publica bajo la [licencia MIT](LICENSE), © 2026-2027 Jesus Rodolfo Gil Farias.

No cubre el material de terceros: cada copia de `vendor/` conserva la licencia indicada en su `SOURCE.md`, y cada submódulo de `external/`, la de su proyecto de origen. El código adaptado dentro de `skills/reference-patterns/assets/` lleva su aviso en `THIRD_PARTY_NOTICES.md`.
