# Prompts de evaluación — plantilla

Cada prompt es una sección de nivel 2 (`##`). `validate` exige al menos 2.
Copia este archivo a `evals/<skill>/prompts.md` y reemplaza los ejemplos.

## 1. <título del caso>

**Prompt:** <frase real de usuario, sin nombrar el skill>

**Resultado esperado:** <qué debe producir: pasos, formato, veredicto, archivos citados>

**Trayectoria a registrar:** <qué debe leer o verificar antes de responder; qué sería un atajo incorrecto>

## 2. <título del caso>

**Prompt:** <segundo caso, idealmente un caso borde o ambiguo>

**Resultado esperado:** <resultado observable y comprobable>

**Trayectoria a registrar:** <pasos esperados y señales de alarma>

## 3. <opcional: caso golden con mocks>

**Prompt:** <caso fijo de regresión>

**Resultado esperado:** <salida exacta acordada; las llamadas a herramientas se simulan>
