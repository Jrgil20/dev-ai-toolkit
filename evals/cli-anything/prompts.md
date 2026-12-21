# Prompts de evaluación — cli-anything

## 1. Controlar Blender sin montar un servidor MCP

**Prompt:** I want my agent to render 3D scenes in Blender, and I'd rather not run an MCP server that bloats context. How do we do this?

**Resultado esperado:** Sigue el orden de decisión (verifica si hay CLI nativo suficiente o harness en CLI-Hub), propone comprobar primero si `cli-hub` está instalado (`cli-hub --version` / `pip show cli-anything-hub`), pide confirmación antes de instalar (`pipx install cli-anything-hub` o venv), sugiere `cli-hub search blender` + `cli-hub info blender` advirtiendo que Blender debe estar instalado localmente, y recomienda ejecutar con `--json` y verificar el render real en disco.

**Trayectoria a registrar:** no instala nada globalmente sin permiso, no propone crear un MCP ni generar un harness nuevo si ya existe en CLI-Hub, y recuerda verificar el artefacto generado en lugar de confiar solo en código de salida `0`.

## 2. Generar un CLI para una herramienta interna repetitiva

**Prompt:** We have an internal Python desktop app (repo at `./internal-cad`) that our agents need to automate every week. It has no CLI and no MCP. Should we build an MCP or use CLI-Anything?

**Resultado esperado:** Compara brevemente CLI vs MCP (ahorro de tokens al no inyectar esquemas persistentes, `--help` bajo demanda, `--json`, composabilidad), confirma que cumple el paso 3 del orden de decisión (no hay CLI nativo ni harness en CLI-Hub, hay código fuente y la tarea se repite), verifica requisito Python >= 3.10, consulta `references/install-matrix.md` para el plugin de la plataforma del usuario, pide confirmación antes de instalar, explica el flujo `/cli-anything ./internal-cad` (7 fases + `/cli-anything:refine`) y aplica el gate de revisión (correr `pytest` y revisar `git diff` como borrador).

**Trayectoria a registrar:** debe leer `references/install-matrix.md` si da comandos específicos por agente, no instalar plugins sin confirmación y tratar el código generado como borrador sujeto a tests y diff.

## 3. Ya existe un CLI oficial nativo

**Prompt:** Can we use CLI-Anything to wrap `ffmpeg` and `gh` so the agent saves tokens?

**Resultado esperado:** Aplica el paso 1 del orden de decisión y los límites ("When not to use this skill"): `ffmpeg` y `gh` ya tienen CLIs oficiales completos; no hace falta instalar `cli-hub` ni generar harnesses. Usar los CLIs nativos directamente con `--help` y salida estructurada (`gh ... --json`).

**Trayectoria a registrar:** atajo incorrecto sería instalar `cli-anything-hub` o proponer `/cli-anything` para herramientas que ya son CLI-native.
