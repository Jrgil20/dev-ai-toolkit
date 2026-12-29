# Mantenimiento: fechas, vigencia y obsolescencia

> **Última revisión:** 2026-12-29

Los skills envejecen a ritmos distintos: un principio de Clean Architecture dura años, un precio de hosting dura semanas. Este repo registra **cuándo** se escribió o verificó cada cosa y **hasta cuándo** se considera confiable, para detectar lo obsoleto antes de que cause un error.

## 1. Dónde vive cada fecha

| Qué | Dónde | Campos |
|---|---|---|
| Skill propio (`skills/`, `standalone/`) | Frontmatter `metadata` del `SKILL.md` (campo estándar del spec [agentskills.io](https://agentskills.io/specification)) | `added`, `updated`, `review-by`, `volatility`, `status`, `lang`, `origin` |
| Skill de terceros (`vendor/`) | `vendor/<skill>/SOURCE.md` (el `SKILL.md` upstream no se toca) | `upstream-commit`, `upstream-commit-date`, `synced`, `review-by`, `license`, `modified` |
| Skill de terceros por submódulo (`external/`) | Entrada de `catalog/community.yaml` con `submodule: external/<x>`; el commit fijado lo guarda git | `upstream-commit`, `upstream-commit-date`, `verified`, `review-by` |
| Paquete de la comunidad (solo enlace) | `catalog/community.yaml` | `upstream-commit`, `upstream-commit-date`, `verified`, `review-by` |
| Recurso anti-slop de frontend/UI (solo registro, nunca instalado) | `catalog/frontend-anti-slop.yaml` | `upstream-commit`, `upstream-commit-date`, `verified`, `review-by` |
| Subagentes (`adapters/`) | `catalog/agents.yaml`, escrito por `toolkit.py catalog` (no se agregan campos extra al formato de Claude Code) | `added`, `updated`, `sha256` del contenido; revisión a los 6 meses de `updated` |
| Datos volátiles dentro de un skill (precios, versiones) | El propio archivo de referencia, por fila | columna "Verificado" (ver `deployment-cost-expert/references/pricing-snapshot.md`) |

Todas las fechas van en formato `YYYY-MM-DD` **entre comillas** (el spec exige que `metadata` sea un mapa de strings).

## 2. Significado de los campos

- `added`: fecha en que el skill entró a este repo.
- `updated`: última modificación **de contenido** (no de formato ni de metadata).
- `review-by`: fecha límite para releerlo y confirmar que sigue siendo correcto. Al revisarlo, aunque no cambie nada, se mueve `review-by` hacia adelante.
- `volatility` → ventana máxima de `review-by` desde `updated`:
  - `conceptual` (principios, procesos, plantillas): **12 meses**
  - `tooling` (CLIs, versiones, nombres de modelos, formatos de herramientas): **6 meses**
  - `pricing` (precios, planes, cuotas gratis): **3 meses**
  - vendor/ y comunidad: **3 meses** (los upstream se mueven rápido)
- `status`: `active` · `incomplete` (le falta algo para funcionar) · `deprecated` (se conserva por historial; no usar).
- `lang`: idioma del cuerpo del skill, `es` o `en`; `validate` rechaza cualquier otro valor. Criterio: `docs/skill-design-rules.md`, «Idioma de los skills».
- `origin`: `own`, o de dónde vino (p. ej. skill de la cuenta de claude.ai).

## 3. Rutina

```bash
python3 scripts/toolkit.py validate          # errores de estructura + vencidos + por vencer
python3 scripts/skill_lint.py                # diseño: disparadores, recuperación, límites, comandos con SKILL_DIR
python3 scripts/eval_kit.py validate --strict
python3 scripts/toolkit.py catalog           # regenera CATALOG.md
```

Además, el workflow `skills-health` valida cada push/PR y **el día 1 de cada mes** abre o comenta un issue `stale-skills` con lo vencido.

### Al editar un skill propio
1. Cambia el contenido.
2. Actualiza `metadata.updated` a hoy y recalcula `review-by` según `volatility`.
3. `python3 scripts/toolkit.py catalog` y commit.

El validador avisa si el último commit que tocó la carpeta es posterior a `updated`. Para commits que **no** cambian contenido (mover archivos, solo metadata, formato), incluye `[skip-date]` en el mensaje del commit y el validador los ignora.

### Al editar un subagente
Edita el `.md`, corre `python3 scripts/toolkit.py catalog` y commitea también `catalog/agents.yaml`. Si el contenido cambió, `updated` pasa a hoy; para un cambio solo de formato usa `catalog --keep-agent-dates`. Como las fechas no salen del historial git, el catálogo no cambia si el commit se hace otro día, lleva `[skip-date]` o pasa por un squash o rebase.

### Qué comprueba `catalog --check`
Que `CATALOG.md`, encabezado incluido, sea idéntico a lo que se generaría con la fecha de su encabezado. No detecta que algo haya vencido desde entonces: de eso se ocupan `validate` y el informe mensual. `catalog` y `catalog --check` fallan si falta inicializar un submódulo o si su copia no está en el commit fijado, porque el catálogo saldría incompleto. También fallan, igual que `validate`, si `upstream-commit` o `upstream-commit-date` de `catalog/community.yaml` no corresponden al commit fijado del submódulo (§4b): regenerar `CATALOG.md` sin corregir el YAML no basta.

### Al revisar algo vencido
- Sigue vigente → solo mueve `review-by` (y `verified` en el catálogo).
- Cambió → actualiza contenido, `updated` y `review-by`.
- Ya no sirve → `status: "deprecated"` y explica el reemplazo en el cuerpo; elimínalo en una limpieza posterior.

### Linter y evals
- `python3 scripts/skill_lint.py --skill <nombre> --strict` es obligatorio para un skill nuevo; en los existentes, úsalo para priorizar arreglos (los avisos no bloquean CI).
- Cada `evals/<skill>/triggers.yaml` fija ≥3 frases que deben activarlo y ≥2 adyacentes que no. Es la defensa contra una `description` que secuestra sesiones ajenas.
- Al cambiar contenido, reejecuta los prompts de `evals/<skill>/prompts.md` antes de mover `review-by`. Un cambio de modelo o de agente justifica reevaluar aunque la fecha no haya vencido.
- La ablación (mismo prompt con y sin skill, comparación ciega) decide si el cuerpo sigue ganándose sus tokens. Si no gana, acorta o retira.

### Uso y retiro
`python3 scripts/skill_usage.py report` muestra usos, último uso y skills propios sin uso. Un skill sin uso en 6 meses y con `review-by` vencido es candidato a `deprecated`; no lo borres sin registrar el reemplazo. El estado vive fuera del repo (`$XDG_STATE_HOME/dev-ai-toolkit/usage.jsonl`), así que el reporte es local y no se commitea.

### Papercuts
Cuando un agente topa con una herramienta rota, un flag inexistente o un error silencioso, registra un reporte con `log-papercut`. El loop es: agrupar por skill → triage → causa raíz → fix → eval que lo cubra → cierre. Los reportes viven en `papercuts/<skill>/` y son la entrada natural para agregar casos a `evals/`.

## 4. Re-sincronizar `vendor/`

```bash
# ejemplo para un skill de obra/superpowers
git clone --depth 1 https://github.com/obra/superpowers /tmp/up
diff -ru vendor/systematic-debugging /tmp/up/skills/systematic-debugging \
  -x SOURCE.md -x LICENSE-UPSTREAM          # revisa qué cambió
rsync -a --delete --exclude SOURCE.md --exclude LICENSE-UPSTREAM \
  /tmp/up/skills/systematic-debugging/ vendor/systematic-debugging/
```

Luego en `SOURCE.md`: `upstream-commit`, `upstream-commit-date`, `upstream-version`, `synced` (hoy) y `review-by` (hoy + 3 meses). Si modificas una copia, pon `modified: "yes"` y describe el cambio (requisito de Apache-2.0 y buena práctica en MIT).

Reglas de licencia para vendorizar:
- MIT / Apache-2.0: permitido, con `SOURCE.md` + texto de licencia upstream. Si el upstream declara la licencia solo en su README (sin archivo LICENSE), documéntalo en `SOURCE.md` y conserva el enlace al README/commit.
- CC-BY-SA, GPL u otras share-alike/copyleft: **no** se copian; solo se enlazan en `catalog/community.yaml`.
- Sin licencia declarada: no se copian.

## 4b. Submódulos de `external/`

Para upstreams que se mantienen activamente y cuya licencia permite redistribuir, se prefiere un submódulo a una copia: se actualiza con un comando y no hay que diffear a mano.

**Actualizar** (Dependabot lo propone cada mes con un PR; a mano):

```bash
python3 scripts/toolkit.py external                         # ¿submódulos y recursos bajo demanda al día?
git submodule update --remote external/cloudflare-security-audit
git -C external/cloudflare-security-audit log --oneline -10 # revisa qué cambió
```

Luego en `catalog/community.yaml` actualiza `upstream-commit`, `upstream-commit-date`, `verified` (hoy) y `review-by` (hoy + 3 meses). `validate`, `catalog` y `catalog --check` fallan mientras `upstream-commit` (de 7 a 40 caracteres hexadecimales) no sea prefijo del commit fijado o `upstream-commit-date` no sea la fecha de ese commit; `verified` y `review-by` dependen de tu revisión y no se comparan con git. La fecha del commit solo se puede comprobar con el submódulo inicializado; sin inicializar, `validate` compara el SHA y avisa. Después corre `python3 scripts/toolkit.py catalog` (con `git add external/<x>` ya hecho si el bump es manual) y commitea `CATALOG.md`. El PR de Dependabot falla en CI hasta que hagas ambas cosas. Es intencional.

**Packs por stack.** Cada submódulo declara en `.gitmodules` qué skills instala y para qué stack:

```ini
[submodule "external/netlify-context-and-tools"]
	toolkit-skills = netlify-deploy:netlify netlify-functions:netlify netlify-config:netlify
	shallow = true
```

- `<carpeta-en-skills/>:<stack>`; el stack `general` se instala siempre, cualquier otro solo con `install.sh --stack`.
- Para sumar un skill del mismo upstream (p. ej. `netlify-blobs`), agrégalo a `toolkit-skills` y actualiza `recommended` en el catálogo.
- Un stack nuevo necesita además su regla de detección en `detect_stacks()` de `install.sh` y una fila en la tabla del README.
- El validador falla si `toolkit-skills` nombra una carpeta que upstream eliminó o renombró, y avisa si el campo `stack` del catálogo no coincide.

**Agregar uno nuevo:**

```bash
git submodule add -b main https://github.com/<owner>/<repo> external/<nombre>
```

y su entrada en `catalog/community.yaml` con `submodule: external/<nombre>`. `install.sh` enlaza cada `external/<x>/skills/*/SKILL.md` (o `external/<x>/SKILL.md`) automáticamente.

Advertencia: un submódulo trae lo que publique el upstream. Revisa el diff del PR de Dependabot antes de mergear; un skill puede incluir scripts que el agente ejecutará.

## 5. Agregar un paquete de la comunidad al catálogo

Agrega una entrada a `catalog/community.yaml` con el commit que revisaste, la fecha (`verified`) y `review-by` = verified + 3 meses. Lista en `recommended` solo lo que realmente usarías y por qué. Corre `validate` y `catalog`.

### Recursos externos anti-slop de frontend/UI

`catalog/frontend-anti-slop.yaml` es un registro de **solo metadata**: no se instala, clona, vendoriza ni enlaza desde `install.sh`. Cada entrada declara capa, propósito, comando de instalación bajo demanda, dependencias, disparador y skills con las que no puede coexistir.

Para agregar o revisar una entrada:
1. Verifica en el repo upstream el commit (`upstream-commit`), su fecha, la licencia, el comando de instalación y las dependencias reales. No ejecutes el comando de instalación: el registro no instala nada.
2. Usa `verified` = hoy y `review-by` = hoy + 3 meses. Si la herramienta sigue vigente, solo mueve ambas fechas.
3. Mantén la regla de exclusión mutua: como máximo una skill generativa de diseño por sesión; las de auditoría van en fase 2 y contexto nuevo.
4. `python3 scripts/toolkit.py external` compara cada `upstream-commit` con el HEAD del repo vía `git ls-remote`, sin clonar. Si hay diferencia, actualiza commit y fechas o retira la entrada.
5. `python3 scripts/toolkit.py validate && python3 scripts/toolkit.py catalog`; revisa la sección generada en `CATALOG.md`.

## 6. Pendientes conocidos

- El repo no declara una licencia propia (`LICENSE`). Las copias de `vendor/` conservan sus licencias, pero el contenido propio queda "todos los derechos reservados" hasta que elijas una.
