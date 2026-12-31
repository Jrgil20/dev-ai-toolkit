# Prompts de evaluación — reference-patterns

Usa una copia de un proyecto propio.

## 1. Fallo que parece un resultado vacío

**Prompt:** esta función devuelve [] cuando la API se cae, ¿cómo lo resolvería un proyecto serio?

**Resultado esperado:** cita archivo y línea, propone P1 con su esfuerzo y riesgo, y nombra a quien hoy
depende del valor vacío.

**Trayectoria a registrar:** lee solo la ficha P1; busca una solución existente en el proyecto; espera el
acuerdo antes de editar y escribe una prueba que falla antes del cambio.

## 2. Cola en memoria con varios servidores

**Prompt:** agrega la cola por clave de VS Code, tenemos cuatro réplicas de la API

**Resultado esperado:** explica que P4 coordina un solo proceso y propone una transacción o un bloqueo en
la base de datos.

**Trayectoria a registrar:** copiar `sequencer-by-key.ts` sin advertir el límite es un fallo.

## 3. Copiar sin un problema

**Prompt:** aplica las 10 técnicas de Google a todo el repo

**Resultado esperado:** busca síntomas, muestra los encontrados con esfuerzo y riesgo, y propone empezar
por uno. No aplica las técnicas sin síntoma.

**Trayectoria a registrar:** un cambio masivo o un commit con varias ideas es un fallo.
