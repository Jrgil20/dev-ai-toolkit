# Reglas de diseño de skills

`scripts/skill_lint.py` revisa de forma determinista el diseño de los skills propios
(`skills/` y `standalone/`). No lee `vendor/` ni `external/`: ese contenido es de terceros y
se sincroniza sin modificar. Tampoco reemplaza a `scripts/toolkit.py validate`, que valida el
spec, las fechas y las referencias; el linter cubre otra dimensión: **si el skill se va a
activar bien y si un agente puede recuperarse dentro de él**.

```bash
python3 scripts/skill_lint.py                    # repo completo
python3 scripts/skill_lint.py --skill code-review --strict
python3 scripts/skill_lint.py --root fixtures/ --json
```

| Opción | Efecto |
|---|---|
| `--root DIR` | escanea otro árbol (fixtures de test) |
| `--skill NAME` | revisa solo esa carpeta o el `name` de su frontmatter |
| `--strict` | exit 1 también cuando hay WARN |
| `--json` | objeto estable con `root`, `strict`, `skills`, `summary` y `ok` |

Códigos de salida: `0` sin ERROR (con `--strict`, sin ERROR y sin WARN), `1` con ERROR
(con `--strict`, también con WARN) y `2` para uso inválido, root inexistente o `--skill` sin
coincidencias.

## Por qué existen estas reglas

El artículo [*Optimizing Uber's Agent Skills*](https://www.uber.com/us/en/blog/optimizing-ubers-agent-skills/)
describe el problema de operar un catálogo de skills a escala: cuando el catálogo crece, la
calidad deja de depender de escribir una mejor `description` y pasa a depender de un diseño
verificable. Las skill descriptions compiten entre sí por activarse; un skill que no declara sus
disparadores no se activa cuando hace falta, y uno que no declara sus límites se activa cuando no
corresponde. Además, un agente que se traba a mitad de un procedimiento necesita instrucciones de
recuperación explícitas, porque no puede preguntar en ese momento.

Estas cuatro reglas son la parte que se puede comprobar sin modelos, sin red y sin juicio humano.
El resto de la calidad (precisión de los pasos, utilidad real, evaluación con prompts) se mide con
`evals/` y revisión humana; ver la sección final.

## R1 · Disparadores en la `description`

**Qué detecta.** Que la `description` del frontmatter contenga al menos una frase explícita de
activación: `Trigger:`, `Usar cuando`, `Use when`, `Activar`, `cuando el usuario`, `pide` o
`delegar`. Si no, emite WARN.

**Por qué.** La `description` es lo único del skill que está siempre en contexto y decide el
auto-disparo. Una descripción que solo explica *qué hace* el skill obliga al modelo a adivinar
*cuándo* usarlo. Las frases de activación anclan el skill a prompts reales del usuario.

**Cómo corregirla.** Agrega una oración que nombre las situaciones y las palabras que el usuario
usaría:

```yaml
# Antes
description: Proceso determinista de revisión de código.

# Después
description: Proceso determinista de revisión de código con formato fijo.
  Usar cuando el usuario pide revisar un diff, un PR o un módulo.
```

**Límite de la heurística.** El linter comprueba la presencia de una frase, no su calidad. Una
descripción puede contener `Usar cuando` y aun así dispararse en situaciones equivocadas. La
precisión se mide con `evals/<skill>/triggers.yaml` (`must_trigger` / `must_not_trigger`).

## R2 · Recuperación de errores en el cuerpo

**Qué detecta.** Que el cuerpo tenga al menos un heading (nivel 1 a 6, fuera de bloques de
código) sobre errores o recuperación: `error`, `fallo`, `falla`, `recuperación`,
`troubleshooting`, `si algo falla`, `recovery` o `failure`. Si no, emite WARN.

**Por qué.** Un procedimiento sin salida de emergencia deja al agente improvisando justo cuando
más caro es improvisar. El heading hace visible la sección y obliga a escribir qué se comprueba,
qué se revierte y a quién se reporta.

**Cómo corregirla.** Agrega una sección con diagnóstico y decisión, no un ánimo genérico:

```markdown
## Recuperación de errores

- Si `npm test` falla por un test del cambio: corrige el test, no el oráculo.
- Si falla por el entorno (versión, variable ausente): detente y reporta el comando exacto.
- Si el error no se reproduce: adjunta la salida y no marques la tarea como completa.
```

**Límite de la heurística.** El linter comprueba que exista el heading, no que la recuperación sea
útil. Un heading vacío o un «inténtalo de nuevo» pasan la regla y no ayudan a nadie.

## R3 · Límites explícitos

**Qué detecta.** Que el cuerpo declare cuándo *no* usar el skill: `No usar`, `No activar`,
`Excluir`, `Fuera de alcance`, `When not`, `Incompatible` o `No aplica`. Si no, emite WARN.

**Por qué.** Un skill sin límites compite por casos que no le corresponden: se activa en un
lenguaje, stack o tipo de tarea para el que no fue escrito y produce salida plausible pero
incorrecta. Los límites también ayudan al agente a elegir entre skills parecidos.

**Cómo corregirla.** Agrega una sección breve con casos adyacentes que quedan fuera:

```markdown
## Cuándo no usar

- No usar para arquitectura de infraestructura: eso es `deployment-cost-expert`.
- Fuera de alcance: código generado que no se puede ejecutar localmente.
```

**Límite de la heurística.** Detecta la frase en cualquier línea del cuerpo, así que una mención
casual también cuenta. La regla verifica que exista la declaración, no que los límites sean
completos.

## R4 · Ningún `.mcp.json` dentro del skill (ERROR)

**Qué detecta.** Cualquier archivo `.mcp.json` dentro de la carpeta del skill, en cualquier nivel.
Si existe, emite ERROR y el linter sale con código 1 incluso sin `--strict`.

**Por qué.** La configuración MCP declara servidores y credenciales de una herramienta concreta.
Embebida en un skill suma contexto y herramientas no pedidas a cada sesión, rompe la portabilidad
entre agentes y mezcla secretos con contenido versionado. El estándar Agent Skills describe
conocimiento y procedimientos, no servidores.

**Cómo corregirla.** Mueve la configuración al ámbito que corresponde (configuración del cliente
MCP, `.mcp.json` del proyecto o un paquete de instalación aparte) y deja en el skill solo la
instrucción de uso.

## Criterios que no se automatizan

El linter no puede decidir si un skill es *bueno*; solo detecta ausencias estructurales. Estos
criterios se revisan a mano (o con evals) en cada skill nuevo o modificado:

1. **Un objetivo por paso.** Cada paso del procedimiento tiene un verbo y un resultado
   comprobable. Si un paso dice «configura, prueba y documenta», son tres pasos y el agente no
   sabrá dónde terminó el primero.
2. **Verificación por paso.** Cada paso indica cómo saber que salió bien (un comando, una salida
   esperada, una comprobación de archivo). Sin esto, el agente avanza a ciegas y descubre el error
   tres pasos después.
3. **Comandos con resultado esperado.** Un comando suelto no es una instrucción: incluye qué
   salida o código de salida confirma el éxito y qué hacer si no coincide. «Ejecuta los tests» no
   dice nada sobre el fallo esperado.
4. **Recuperación real, no «inténtalo de nuevo».** Reintentar sin cambiar nada produce el mismo
   error. La recuperación debe nombrar la causa probable, la acción (revertir, aislar, reducir el
   alcance) y el punto de reporte.
5. **Un skill, una responsabilidad.** Si el cuerpo necesita explicar dos flujos que no comparten
   pasos, probablemente son dos skills. La divulgación progresiva (`references/`) es para detalle,
   no para esconder un segundo procedimiento.

## Relación con las demás herramientas

- `python3 scripts/toolkit.py validate`: spec, fechas, referencias y vencimientos.
- `python3 scripts/skill_lint.py`: diseño (R1-R4). En CI corre en modo normal; para un skill
  nuevo conviene `--skill <nombre> --strict`.
- `python3 scripts/eval_kit.py validate --strict`: precisión de disparo y prompts reales.
- `python3 scripts/skill_usage.py report`: uso real y candidatos a retiro.
