# Papercut: El arranque de SDCC para PIC14 no enlaza con gputils y el programa nunca llega a main

- **Fecha**: 2026-12-06 02:57:50
- **Skill**: pic-lab-sim
- **Agente**: opencode
- **Estado**: open

## Objetivo

El arranque de SDCC para PIC14 no enlaza con gputils y el programa nunca llega a main

## Esperado

sdcc -mpic14 + gplink genera un .hex que arranca y ejecuta main

## Ocurrido

gplink avisa 'Relocation symbol _cinit has no section'; el hex queda en un lazo de copia o limpia RAM pisando FSR por los espejos de banco

## Workaround

Ignorar el crt0 de libsdcc y escribir GOTO main en la palabra 0; fijar la configuracion (0x3FF1 para 16F84A, 0x3F71 para 16F877A)

## Fix propuesto

Documentar el arranque minimo y validar en el .map que _main existe antes de parchear; no limpiar RAM por INDF
