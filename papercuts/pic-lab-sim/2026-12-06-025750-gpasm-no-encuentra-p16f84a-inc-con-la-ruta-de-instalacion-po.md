# Papercut: gpasm no encuentra p16f84a.inc con la ruta de instalacion por defecto

- **Fecha**: 2026-12-06 02:57:50
- **Skill**: pic-lab-sim
- **Agente**: opencode
- **Estado**: open

## Objetivo

gpasm no encuentra p16f84a.inc con la ruta de instalacion por defecto

## Esperado

gpasm resuelve los .inc desde su carpeta header sin flags extra

## Ocurrido

Error[105] Cannot open file. Include file p16f84a.inc not found, aunque el archivo existe en %GPUTILS%\header

## Workaround

Pasar -I "%GPUTILS%\header" en cada invocacion o definir GPUTILS_HEADER_PATH

## Fix propuesto

Que el instalador registre la ruta de headers o que gpasm la resuelva con espacios en la ruta
