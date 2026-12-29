# Papercut: skills/agy/SKILL.md lista IDs de modelo obsoletos ausentes de agy models

- **Fecha**: 2026-12-20 00:14:46
- **Skill**: agy
- **Agente**: opencode
- **Estado**: fixed

## Objetivo

skills/agy/SKILL.md lista IDs de modelo obsoletos ausentes de agy models

## Esperado

El modelo por defecto y la tabla de seleccion de SKILL.md usan IDs vigentes que aparecen en la salida de agy models.

## Ocurrido

agy models muestra las familias gemini-4-neon-*, gemini-4-carbon-*, gemini-helium-* y gemini-4-hydrogen-*, pero no incluye gemini-3.8-flash-medium ni gemini-3.8-flash-high, que SKILL.md indica como modelo por defecto y opcion de esfuerzo alto.

## Workaround

Ejecutar agy models y elegir manualmente un ID listado, ajustando --effort al sufijo del ID.

## Fix propuesto

Actualizar en SKILL.md el modelo por defecto y la tabla de IDs a los vigentes, o indicar que se descubran con agy models.

## Resolución

- **2026-12-28:** IDs actualizados en `skills/agy/SKILL.md` a `gemini-4-neon-medium` / `gemini-4-neon-high`, verificados con `agy models`.
