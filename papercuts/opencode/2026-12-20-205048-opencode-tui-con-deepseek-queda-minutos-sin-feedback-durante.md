# Papercut: OpenCode TUI con DeepSeek queda minutos sin feedback durante tools sincronos largos

- **Fecha**: 2026-12-20 20:50:48
- **Skill**: opencode
- **Agente**: opencode
- **Estado**: open

## Objetivo

OpenCode TUI con DeepSeek queda minutos sin feedback durante tools sincronos largos

## Esperado

El asistente avisa en texto antes de una operación larga y reporta progreso entre llamadas; la sesión no queda minutos sin feedback visible.

## Ocurrido

En dos sesiones locales de OpenCode con `opencode-go/deepseek-v4.1-flash` (variante `max`) del 2026-12-20:
- Sesión 19:28–20:44: tras pedir un commit a main, un loop `for t in tests/*_test.sh` en Git Bash (salida de cada test redirigida a `/tmp/t.out`) ejecutó corridas de 162.8 s y 161.2 s; la tercera tardó 601.3 s y OpenCode la pasó a segundo plano al alcanzar el timeout de 600 s. Solo 2 de 31 mensajes del asistente tenían texto visible.
- Sesión 14:42–18:28: 473 llamadas a herramientas, 16 de más de 60 s (máximos 617.7 s, 472.0 s y 425.7 s), razonamientos de hasta ~29 000 caracteres; solo 18 de 350 mensajes del asistente tenían texto visible.
- Mientras una tool se ejecuta, la sesión no puede emitir texto nuevo: el TUI muestra la llamada/spinner y el bloque de razonamiento no aparece como respuesta.

## Workaround

Ninguno aplicado durante las sesiones; se esperó a que terminara la tool y el usuario abrió otra sesión para reportar la falta de feedback.

## Fix propuesto

No aplicado (decisión del usuario: solo documentar). Si se retoma: aviso visible antes de comandos de más de ~20 s; timeout de 60–120 s por comando; ejecutar tests por archivo en vez de un loop completo; estado breve cada ~3 tool calls o 30–45 s; y avisar de inmediato si una tool pasa a segundo plano.
