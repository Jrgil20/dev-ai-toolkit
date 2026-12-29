# Evals de skills

Evaluaciones **mínimas y reproducibles**. Los tests y CI no llaman a modelos; el
circuito 1 se ejecuta a mano en la laptop contra el CLI `opencode` (por defecto) o
`agy` (`--runner agy`). Este directorio define qué casos debe superar un skill y
cómo registrarlos.

## Layout

```
evals/
├── README.md                 # este protocolo
├── _template/                # plantilla; `validate` la ignora
│   ├── triggers.yaml
│   └── prompts.md
└── <skill>/
    ├── triggers.yaml         # must_trigger (≥3) · must_not_trigger (≥2) · notes
    └── prompts.md            # ≥2 prompts reales, cada uno en una sección "##"
```

`triggers.yaml` mide el **auto-disparo** (la `description` del skill). `prompts.md`
mide la **calidad de la ejecución** una vez activado.

## Distribución del esfuerzo

| Parte | Qué cubre | Cómo se evalúa |
|---|---|---|
| **5 % golden con mocks** | Casos fijos de regresión: routing, formato de salida, pasos obligatorios. | Respuestas y llamadas a herramientas simuladas (*mocks*) para que el resultado sea reproducible y barato. Los tests y CI no llaman a un modelo; el circuito local (`run`) es manual y opt-in. |
| **80 % prompts reales graduados por trayectoria** | Casos tomados de conversaciones reales, ordenados de simple a complejo. | Se evalúa la **trayectoria** (qué leyó, qué pasos siguió, qué verificó), no solo la respuesta final. |
| **15 % juicio del autor** | Tono, utilidad, criterio, casos ambiguos. | Revisión humana registrada en la columna de notas. |

El 80 % es el núcleo: un prompt realista vale más que diez casos inventados. Los
golden con mocks solo protegen lo que ya funciona; no descubren problemas nuevos.

## Ablación

Para al menos un caso por skill, ejecuta **el mismo prompt con el skill activo y sin
él** y compara las dos salidas **a ciegas** (sin saber cuál usó el skill). Si no hay
diferencia medible, el skill no aporta lo suficiente: ajusta la `description` o el
cuerpo, o considera retirarlo. Registra la comparación en las notas.

## Cómo ejecutar sin infraestructura de modelos

1. `python3 scripts/eval_kit.py sheet <skill>` imprime la hoja de ejecución.
2. Copia cada prompt en una sesión limpia de tu agente, **sin nombrar el skill**.
3. Anota si se auto-disparó, la trayectoria observada, el resultado y las notas.
4. Para los golden, usa un fixture o una respuesta simulada ya acordada; el método
   golden no ejecuta modelos, APIs ni red.
5. Guarda la hoja completada junto al PR o en el issue de revisión del skill. No
   commitees transcripciones con datos privados.

## Circuito 1 — laptop

Primer circuito real de activación: se ejecuta a mano en esta máquina, contra el CLI
`opencode` (`--runner opencode`, por defecto) o `agy` (`--runner agy`), y mide si la
`description` hace que el skill se dispare. **No mide la calidad de la respuesta**;
para eso están `prompts.md` y la ablación.

**Requisitos**

- CLI `opencode` o `agy` en `PATH` e iniciado (auth vigente).
- Un modelo con acceso (`proveedor/modelo` en OpenCode, o nombre de modelo en `agy`; opcional).
- Red disponible: el circuito crea sesiones reales.

```bash
python3 scripts/eval_kit.py run code-review --model <proveedor/modelo>
python3 scripts/eval_kit.py run code-review --runner agy
python3 scripts/eval_kit.py run code-review --model <proveedor/modelo> --case must --fail-on-miss
python3 scripts/eval_kit.py run code-review --dry-run   # ver comandos sin gastar
```

Por cada caso crea un directorio temporal (`mktemp -d`) y ejecuta:

```bash
# opencode (por defecto)
opencode run --format json --archived [--model M] <prompt>

# agy (--runner agy)
agy -p <prompt> --output-format stream-json --print-timeout <S>s [--model M]
```

El JSON de OpenCode es JSONL. Un evento `tool_use` cuenta como activación si
`part.tool` (o `tool` en la raíz) es `skill` y el nombre buscado aparece en
`part.state.input.name`, `part.state.input.id` o `part.state.rawInput` parseado como
JSON. En `agy` (`--output-format stream-json`), cuenta como activación todo evento
`step_update` de `read_file` o `view_file` cuya ruta termine en
`.../skills/<skill>/SKILL.md` o `.../standalone/<skill>/SKILL.md`. También se
registran los demás skills invocados o leídos. Si no hay eventos o aparece un error
(`"type":"error"` en OpenCode; `event: "result"` con `status: "ERROR"` en `agy`), el
caso queda **`error`**, no «no disparó»; si todos los casos son error, el comando sale
con 2 y un mensaje accionable.

| Código de `run` | Significado |
|---|---|
| 0 | casos ejecutados; con `--fail-on-miss`, además sin fallos ni errores |
| 1 | `--fail-on-miss` y algún caso falló o dio error |
| 2 | uso inválido, el informe no se pudo guardar, o todos los casos dieron error |
| 128+N | interrumpido por la señal N (130 con Ctrl-C); termina la CLI y no guarda resultados |

**Qué mide**: activación en `must_trigger` (debe disparar) y `must_not_trigger` (no
debe disparar). **Qué no mide**: calidad, formato ni trayectoria de la respuesta.

**Límite estadístico**: una corrida es una muestra, no un veredicto. Un 70–90 % es más
informativo que un 100 %; un 100 % suele indicar prompts demasiado obvios. Repite en
otro momento o con otro modelo antes de concluir.

**Costo**: cada caso abre una sesión limpia y paga el catálogo completo de skills
antes del prompt; en esta máquina son ~28k tokens por caso. Usa `--dry-run`,
`--case must` y un modelo económico para iterar; reserva el modelo bueno para la
corrida final.

**Salida**: por defecto escribe `evals/<skill>/runs/YYYY-MM-DD-HHMMSS.md` y nunca
sobrescribe (sufija `-2`, `-3`… si coincide el segundo). `--out -` imprime a stdout,
`--out PATH` escribe en esa ruta y `--json` emite el resultado legible por máquina.
El destino se comprueba antes del primer caso. Si aun así falla al guardar, el informe
anterior queda intacto, el nuevo va a la carpeta temporal del sistema (la ruta sale por
stderr) o, en último caso, a stdout, y el comando sale 2.

Un archivo existente se guarda de una de estas formas, elegida antes de evaluar:

- **Reemplazo atómico** (lo normal): inodo nuevo; conserva el modo, no el dueño ni las ACL.
- **Reescritura en su sitio**, si tiene enlaces duros o su carpeta no permite reemplazarlo:
  si la escritura falla repone lo anterior, pero un corte del proceso puede dejarlo a medias.
- **Rechazo** (sale 2, sin ejecutar casos) si tampoco se puede leer para reponerlo.

Sin `--fail-on-miss` el comando reporta y sale 0; con el flag sale 1 si hay mismatch.

**Aislamiento de efectos secundarios**: el runner exporta `PAPERCUTS_ROOT=<directorio
del caso>` para que los skills que escriben (como `log-papercut`) lo hagan dentro del
temporal y no en el repo. Cualquier skill con otro efecto secundario debe honrar una
variable equivalente antes de entrar al circuito.

CI y entornos remotos son circuitos posteriores: los tests y CI no ejecutan modelos
(usan CLIs falsos en `PATH`); `run` es el circuito manual que sí abre sesiones
reales.

## Qué registrar

- Fecha, modelo y `metadata.updated` del skill evaluado.
- Si el skill se auto-disparó (Sí/No) y qué parte de la `description` lo decidió.
- Trayectoria: archivos leídos, pasos seguidos, verificaciones ejecutadas.
- Resultado: ¿cumple el resultado esperado? ¿inventó hallazgos o se saltó pasos?
- Notas: ablación, dudas, frases que deberían agregarse a `triggers.yaml`.

## Umbral y periodicidad

- **70–90 % de acierto** en `must_trigger` y **cero falsos positivos** en
  `must_not_trigger`. Un 100 % suele indicar casos demasiado obvios: el eval no mide
  nada. Por debajo del 70 %, la `description` necesita trabajo.
- Re-evalúa cuando cambie la `description` o el cuerpo, al corregir un *papercut*,
  antes de actualizar `review-by` (tooling: 6 meses; conceptual: 12) y al menos una
  vez por trimestre para los skills más usados.

## Comandos

```bash
python3 scripts/eval_kit.py validate            # WARN si falta prompts.md
python3 scripts/eval_kit.py validate --strict   # prompts.md obligatorio
python3 scripts/eval_kit.py list                # skills con evals
python3 scripts/eval_kit.py sheet code-review   # hoja imprimible
python3 scripts/eval_kit.py run code-review --dry-run          # circuito 1 sin gastar
python3 scripts/eval_kit.py run code-review --model <prov/modelo>  # corrida real (opencode)
python3 scripts/eval_kit.py run code-review --runner agy           # corrida real (agy)
```

`validate` comprueba: skill existente en `skills/` o `standalone/`, `triggers.yaml`
con `must_trigger` (≥3 frases no vacías) y `must_not_trigger` (≥2), sin duplicados
entre ambas listas, y `prompts.md` con ≥2 secciones `##`. Ignora `_template` y
cualquier carpeta que empiece por `_`.

## Agregar evals a un skill

1. Copia `evals/_template/` a `evals/<skill>/`.
2. Escribe frases reales de usuario que **deben** activarlo y frases adyacentes que
   **no** (otro skill o ninguna acción).
3. Redacta ≥2 prompts con resultado esperado y qué trayectoria registrar.
4. Ejecuta `validate --strict` y la hoja; guarda la evidencia con el cambio.
