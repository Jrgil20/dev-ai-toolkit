# Papercut: agy-run.sh sale 65 en --mode plan ante un comando shell de solo lectura

- **Fecha**: 2026-12-20 00:14:47
- **Skill**: agy
- **Agente**: opencode
- **Estado**: open

## Objetivo

agy-run.sh sale 65 en --mode plan ante un comando shell de solo lectura

## Esperado

En --mode plan el agente puede inspeccionar el repositorio con comandos shell de solo lectura sin que agy-run.sh termine con codigo 65.

## Ocurrido

Sin una regla command(...) en la configuracion de agy ni una instruccion explicita en el prompt que prohiba herramientas shell, el agente intenta un comando shell de solo lectura en modo headless; agy lo auto-deniega y agy-run.sh sale 65 con el aviso de permiso auto-denied.

## Workaround

Agregar al prompt una instruccion explicita de no usar herramientas shell, o anadir una regla command(...) acotada en la configuracion de agy.

## Fix propuesto

Permitir comandos de solo lectura en --mode plan o documentar en SKILL.md que ese modo exige una regla command(...) o una prohibicion explicita de shell en el prompt.
