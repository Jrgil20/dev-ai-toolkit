---
name: log-papercut
description: "Registra fricción real de herramientas y flujos de trabajo (comando roto, flag inexistente, salida 0 con error, resultado silenciosamente vacío) como un reporte estructurado y versionado en papercuts/, con workaround y fix propuesto. Usar cuando una herramienta falla, cuando el usuario pide «registra un papercut» o «anota esta fricción», cuando aparece un workaround que oculta un defecto, o cuando un comando no se comporta como dice su ayuda."
metadata:
  added: "2026-12-02"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Registrar un papercut

Un **papercut** es una fricción pequeña y reproducible: la herramienta no hace lo que su ayuda o documentación promete, y cuesta tiempo o obliga a un workaround. Este skill la convierte en evidencia accionable, no en una queja.

## Cuándo usarlo

- Un script o comando falla de forma reproducible.
- Una flag documentada no existe o se ignora en silencio.
- Un comando sale 0 pero el resultado está vacío o es incorrecto.
- Hay que aplicar un workaround para poder avanzar.
- El usuario dice «registra un papercut» o «anota esta fricción».

## Proceso (orden fijo)

1. **Reproducir la fricción dos veces** con el comando mínimo. Si no se reproduce, no la registres todavía: anota las condiciones y vuelve a intentarlo.
2. **Separar hecho de interpretación.** Reúne el comando exacto, el resultado esperado (cita la ayuda o la documentación), el resultado observado y el workaround aplicado.
3. **Elegir el skill dueño.** `--skill` es el skill o la herramienta afectada, no el proyecto donde ocurrió. Usa su nombre de carpeta (`verification-metrics`, `install-sh`).
4. **Redactar un título de una frase** en términos observables: «`catch-rate.sh` sale 0 con ledger vacío», no «el script está mal».
5. **Crear el reporte** con el script:
   ```bash
   bash "$SKILL_DIR/scripts/papercut.sh \
     --skill verification-metrics \
     --title "catch-rate.sh sale 0 con ledger vacío" \
     --expected "Sale 2 y explica que el ledger está vacío" \
     --happened "Sale 0 y no imprime nada" \
     --workaround "Revisar el CSV a mano" \
     --fix "Validar que exista al menos una fila" \
     --agent claude-code
   ```
6. **Verificar el archivo creado.** Revisa la ruta impresa, que el estado sea `open` y que no haya secretos, tokens ni rutas personales.
7. **Evitar duplicados.** Si ya existe un reporte del mismo skill con la misma causa, agrega una ocurrencia fechada en ese archivo en vez de crear otro. El formato exacto está en `references/report-format.md`.
8. **Devolver la ruta** al usuario y el siguiente paso: triage según `papercuts/README.md`. No cierres el reporte tú mismo.

## Recuperación de errores (si algo falla)

- **Exit 2:** falta `--skill`/`--title` o un valor es inválido. Ejecuta `bash "$SKILL_DIR/scripts/papercut.sh --help` y corrige el argumento.
- **Exit 1 con «ya existe»:** dos reportes con el mismo título en el mismo segundo. Espera un segundo o ajusta el título; nunca borres el archivo existente.
- **Skill inválido:** usa solo minúsculas ASCII, números y guiones; debe ser el skill o la herramienta afectada, no el proyecto donde ocurrió.
- **Sin permiso de escritura:** repite con `--dir <ruta escribible>` y mueve el archivo al repo después.
- **No reproduce:** no inventes el «ocurrido». Registra las condiciones y el intento fallido como evidencia.

## Límites: cuándo no usar este skill

- **No usar** para bugs de producto ni pedidos de features: eso va al issue tracker del proyecto.
- No registres incidentes de seguridad, credenciales ni datos de clientes; usa el canal privado.
- No registres opiniones, estilo o «sería bueno que» sin una fricción observable.
- No dupliques una causa ya reportada: agrupa ocurrencias en el reporte existente.
- No adjuntes logs completos ni rutas absolutas personales; resume la evidencia.

## Formato y triage

- Formato exacto, ejemplo completo y reglas: `references/report-format.md`.
- Script: `scripts/papercut.sh` (`--help` documenta todas las opciones).
- En un circuito de evaluación, el runner exporta `PAPERCUTS_ROOT` al directorio temporal
  del caso; no pases `--dir` ni sobrescribas esa variable, o el reporte caerá en el repo real.
- Ciclo de triage, estados y qué no incluir: [`papercuts/README.md`](../../papercuts/README.md).

## Rutas de scripts

En los ejemplos, `SKILL_DIR` es la carpeta donde está instalado este skill (por ejemplo `~/.claude/skills/<nombre>` o `skills/<nombre>` en este repo).
