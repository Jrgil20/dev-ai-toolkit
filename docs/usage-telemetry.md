# Telemetría local de uso de skills

`scripts/skill_usage.py` registra **cuándo se invocó cada skill** para decidir qué
mantener, qué mejorar y qué retirar. Es local, privado y determinista: no usa red, no
llama modelos y solo depende de la biblioteca estándar de Python 3.9+ y de `git`.

## Qué guarda y qué no

Cada invocación agrega una línea JSON a `usage.jsonl` con exactamente cinco campos:

```json
{"ts": "2026-12-02T14:03:05Z", "skill": "code-review", "trigger": "auto", "source": "claude-code", "commit": "a1b2c3d"}
```

| Campo | Contenido |
|---|---|
| `ts` | Momento UTC en ISO 8601 (`...Z`). |
| `skill` | Nombre del skill (`^[a-z0-9]+(-[a-z0-9]+)*$`). |
| `trigger` | `auto` (lo activó el agente) o `manual` (lo pediste tú). |
| `source` | Agente o mecanismo que lo invocó (`claude-code`, `cli`…). |
| `commit` | SHA corto del repo del toolkit en ese momento, o `unknown`. |

**Nunca** se guardan prompts, mensajes del usuario, rutas, nombres de proyecto,
contenido de archivos, transcripciones ni resultados de herramientas. El hook descarta
todo lo demás que traiga el JSON de entrada; el registro se construye solo con los cinco
campos de arriba.

El estado vive **fuera del repositorio**, así que no se commitea ni viaja con `install.sh`.
Puedes borrar el archivo cuando quieras: la telemetría se reinicia sin afectar nada más.

## Precedencia del estado

El directorio de estado se resuelve en este orden (gana el primero definido; el
directorio se crea al primer evento):

1. `--state-dir DIR`
2. `$DEV_AI_TOOLKIT_STATE_DIR`
3. `$XDG_STATE_HOME/dev-ai-toolkit`
4. `~/.local/state/dev-ai-toolkit`

El archivo es siempre `usage.jsonl` dentro de ese directorio. Ejemplo para aislar una
prueba:

```bash
python3 scripts/skill_usage.py log --skill code-review --state-dir /tmp/estado-prueba
python3 scripts/skill_usage.py report --state-dir /tmp/estado-prueba
```

## Registrar uso

A mano (por defecto `--trigger manual`, `--source unknown`):

```bash
python3 scripts/skill_usage.py log --skill code-review
python3 scripts/skill_usage.py log --skill ddd-patterns --trigger auto --source cursor
```

Desde un hook, con el JSON del evento por stdin:

```bash
echo '{"tool_input":{"skill":"code-review"}}' |
  python3 scripts/skill_usage.py log --from-hook --source claude-code
```

`--from-hook` toma el nombre de `tool_input.skill`, luego de `tool_input.name` y por
último de `skill`. Con `--from-hook`, el trigger por defecto es `auto`. Si no hay skill,
el JSON es inválido o el nombre no cumple el patrón, **sale 0 en silencio y no escribe**:
un hook nunca debe romper ni ensuciar la sesión.

Nombre inválido en uso manual (por ejemplo `Code_Review` o `../fuera`) → exit 2 y no
escribe. El script no valida que el skill exista: registra lo que el agente invocó.

## Hook `PostToolUse` en Claude Code

En `~/.claude/settings.json` (nivel usuario) o `.claude/settings.json` (nivel proyecto):

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Skill",
        "hooks": [
          {
            "type": "command",
            "command": "python3 /ruta/a/dev-ai-toolkit/scripts/skill_usage.py log --from-hook --source claude-code"
          }
        ]
      }
    ]
  }
}
```

Detalles:

- `matcher: "Skill"` limita el hook a la herramienta que carga skills; el resto de
  herramientas no genera eventos.
- Usa la **ruta absoluta** al script: el hook puede ejecutarse desde el directorio del
  proyecto, no desde el clon del toolkit.
- Si el JSON del hook no trae el nombre del skill, el hook no escribe nada y la sesión
  sigue igual.
- Para verificar que funciona, invoca un skill y luego corre
  `python3 scripts/skill_usage.py report --days 1`.

## Otros agentes

El contrato es mínimo: ejecutar el comando después de invocar un skill y pasar por stdin
un JSON con `tool_input.skill` (o `tool_input.name`, o `skill`). Cualquier agente con
hooks de post-herramienta sirve; solo cambia el archivo de configuración y el valor de
`--source`:

| Agente | Dónde va el hook | `--source` sugerido |
|---|---|---|
| Claude Code | `settings.json` → `hooks.PostToolUse` (matcher `Skill`) | `claude-code` |
| Cursor | hooks de Cursor (post-tool), mismo comando | `cursor` |
| OpenCode | plugin/hook del runtime que invoque el comando | `opencode` |
| Gemini CLI | hooks de la CLI, mismo comando | `gemini-cli` |
| Sin hooks | alias o llamada manual al terminar la sesión | el que elijas |

`--source` admite hasta 40 letras, números, `.`, `_` o `-`. Con otro valor, `log` a mano sale con 2,
pero el hook no registra nada y sale con 0: nunca debe interrumpir al agente. Un skill de plugin
(`plugin:skill`) se guarda solo como `skill`, así que cuenta junto con uno propio del mismo nombre.

Si el agente no entrega el nombre del skill en el JSON, no adaptes el hook a ciegas:
registra a mano con `log --skill NAME --trigger manual --source <agente>` o desde un
wrapper propio que conozca el nombre. El script no adivina.

## Leer el reporte

```bash
python3 scripts/skill_usage.py report                 # últimos 30 días
python3 scripts/skill_usage.py report --days 90       # ventana trimestral
python3 scripts/skill_usage.py report --json          # para scripts o dashboards
```

El reporte muestra: total de eventos del periodo, usos por skill, último uso, reparto
`auto`/`manual` y la lista de **skills propios** (`skills/` y `standalone/`) **sin uso en
el periodo**, con su fecha `added`. Las líneas JSONL malformadas se ignoran con un aviso
en stderr y el reporte sigue (siempre exit 0).

`--json` entrega el mismo contenido con las claves `generated_at`, `days`, `state_dir`,
`state_file`, `total`, `auto`, `manual`, `malformed`, `skills` y `unused`.

### Uso junto a `review-by`

La telemetría **no sustituye** la política de fechas de `docs/maintenance.md`: `review-by`
sigue siendo la fuente de verdad de vigencia, y un skill sin uso no vence solo. Se leen
juntas para priorizar:

1. `python3 scripts/toolkit.py validate` → qué está vencido o por vencer.
2. `python3 scripts/skill_usage.py report --days 90` → qué no se invocó en tres meses.
3. Candidato a retiro: **sin uso en el periodo y `review-by` vencido** (o dos ciclos de
   revisión sin uso). Un skill de nicho puede tener poco uso y seguir siendo valioso:
   confirma con el motivo antes de retirarlo.
4. Antes de retirar: marca `metadata.status: deprecated`, conserva el historial y borra
   el skill en un commit aparte. Si vuelve a usarse, la telemetría lo mostrará de nuevo.

La telemetría es por máquina y por clon: no compara entre equipos ni personas.

## Pruebas

```bash
bash tests/skill_usage_test.sh
```

Cubren `log`/`report`, `--json`, nombre inválido, hook válido, hook sin skill, JSON
malformado en archivo, precedencia del estado y ausencia de contenido sensible. Usan un
`state-dir` temporal y nunca tocan tu HOME real.
