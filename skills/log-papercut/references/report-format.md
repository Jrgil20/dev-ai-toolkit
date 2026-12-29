# Formato de un reporte de papercut

Cada papercut es **un archivo Markdown** creado por `scripts/papercut.sh` en:

```text
papercuts/<skill>/YYYY-MM-DD-HHMMSS-<slug>.md
```

- `<skill>`: el skill o la herramienta afectada (minúsculas, números y guiones).
- `YYYY-MM-DD-HHMMSS`: fecha y hora local del registro.
- `<slug>`: el título en ASCII minúsculas, con guiones; el script lo deriva y lo recorta a 60 caracteres.

No renombres ni muevas el archivo a mano: el nombre es la clave de orden cronológico del triage.

## Formato exacto

```markdown
# Papercut: <título>

- **Fecha**: YYYY-MM-DD HH:MM:SS
- **Skill**: <skill>
- **Agente**: <agente o (no informado)>
- **Estado**: open

## Objetivo

<qué se intentaba lograr, en una frase>

## Esperado

<comportamiento documentado, con la cita de la ayuda o documentación>

## Ocurrido

<comportamiento real, con el comando mínimo y la salida relevante>

## Workaround

<alternativa aplicada para seguir trabajando, o (no informado)>

## Fix propuesto

<acción concreta para el dueño del skill o herramienta, o (no informado)>
```

`Objetivo` sale de `--goal`; sin esa opción, repite el título. Los campos `Fecha`, `Skill` y `Estado` los escribe el script. `Estado` nace como `open`; los demás estados del ciclo de vida están en `papercuts/README.md`.

## Ejemplo completo

````markdown
# Papercut: catch-rate.sh sale 0 con un ledger vacío

- **Fecha**: 2026-12-02 10:11:12
- **Skill**: verification-metrics
- **Agente**: claude-code
- **Estado**: open

## Objetivo

Calcular la tasa de captura automática sobre un ledger recién creado.

## Esperado

La ayuda indica que un CSV inválido o vacío sale con código 2 y un mensaje de error en stderr.

## Ocurrido

```console
$ bash skills/verification-metrics/scripts/catch-rate.sh ledger-vacio.csv
# (sin salida)
$ echo $?
0
```

El archivo `ledger-vacio.csv` solo tenía el encabezado; no se imprimió el reporte ni un error.

## Workaround

Revisar el CSV a mano y comprobar que tenga al menos una fila de datos.

## Fix propuesto

Validar `total == 0` después de leer el CSV y salir con código 2 explicando que el ledger no tiene filas.
````

## Reglas

1. **Un hecho por reporte.** Si hay dos fallos independientes, crea dos archivos; si es la misma causa en otro contexto, agrega una ocurrencia fechada al reporte existente.
2. **Hechos, no adjetivos.** Incluye el comando mínimo, la salida observada y el resultado esperado citado de la ayuda o documentación. No afirmes una causa raíz sin evidencia.
3. **Sin secretos.** Nunca incluyas tokens, contraseñas, cookies, claves de API, URLs con credenciales ni datos de clientes. Redacta o recorta antes de guardar.
4. **Sin rutas personales.** Sustituye `/home/<usuario>/...` por `$HOME/...` o por una ruta relativa al repo.
5. **Sin logs completos.** Copia solo las líneas que prueban el comportamiento; el reporte es evidencia, no un volcado.
6. **Título observable.** Una frase que describa qué se esperaba y qué pasó; evita nombres de personas o juicios («el script está mal»).
7. **Workaround honesto.** Si no hubo workaround, deja el marcador `(no informado)`; no inventes una solución.
8. **No cierres el reporte al crearlo.** El cambio de `open` a `fixed` ocurre en el triage, con el commit o PR que lo corrige.
