# Papercuts

Un **papercut** es una fricción pequeña y real de una herramienta o skill: una flag que no existe, un comando que sale 0 con error, una salida silenciosamente vacía o un workaround que hay que aplicar para seguir. No es un bug de producto ni una idea de mejora: es evidencia de que la herramienta no cumple lo que promete.

Los reportes viven **versionados en este repositorio**, agrupados por el skill o la herramienta afectada:

```text
papercuts/
└── <skill>/
    └── YYYY-MM-DD-HHMMSS-<slug>.md
```

El nombre lo genera `skills/log-papercut/scripts/papercut.sh`; no lo renombres a mano. El formato exacto, un ejemplo y las reglas de redacción están en `skills/log-papercut/references/report-format.md`.

## Crear un reporte

```bash
bash skills/log-papercut/scripts/papercut.sh \
  --skill verification-metrics \
  --title "catch-rate.sh sale 0 con ledger vacío" \
  --expected "Sale 2 y explica que el ledger está vacío" \
  --happened "Sale 0 y no imprime nada" \
  --workaround "Revisar el CSV a mano" \
  --fix "Validar que exista al menos una fila" \
  --agent claude-code
```

`--skill` es la herramienta afectada, no el proyecto donde ocurrió. `--title` describe un hecho observable. El reporte nace en estado `open`. `--goal` (opcional) describe qué intentabas lograr; sin él, se repite el título.

Si ya hay un reporte `open` o `triaged` del mismo skill con el mismo título, el script no crea otro: sale con 1 y muestra cuál es. Usa `--allow-duplicate` solo si es de verdad un caso distinto.

## Enviarlo al proyecto

Si instalaste el toolkit y no tienes permiso de escritura, tu papercut queda solo en tu copia. Para compartirlo, dile a tu agente «quiero colaborar con dev-ai-toolkit»: el skill `toolkit-contribute` lo convierte en un issue saneado y lo envía si lo apruebas.

## Loop de triage

1. **Agrupar.** Revisa `papercuts/` por skill. Varias ocurrencias de la misma causa son un solo problema con un contador, no varios reportes.
2. **Triaje.** Reproduce el fallo con el comando mínimo. Asigna dueño, severidad (tiempo perdido × frecuencia) y estado `triaged`, `wontfix` o `duplicate`. Si falta información, pídela antes de priorizar.
3. **Causa raíz.** Localiza la capa que falla: ayuda/descripción desactualizada, flag no implementada, parser que ignora un error, salida vacía sin validación o test ausente.
4. **Fix.** Aplica el cambio más pequeño que elimina la fricción. Si el fix es grande, divídelo y enlaza los reportes que cubre.
5. **Eval.** Agrega la prueba que habría detectado el papercut: test de regresión, caso de eval o regla determinista. Sin evidencia de que no vuelve, el fix no está cerrado.
6. **Cierre.** Marca `fixed`, enlaza commit/PR y la prueba. Conserva el archivo: el historial de fricción es evidencia para decidir qué automatizar y qué retirar.

## Estados

| Estado | Significado |
|---|---|
| `open` | Registrado y reproducible, aún sin triaje. |
| `triaged` | Reproducido, con dueño y prioridad asignados. |
| `fixed` | Corregido con commit/PR y prueba de regresión enlazados. |
| `wontfix` | Decisión razonada de no corregir (documenta por qué). |
| `duplicate` | Misma causa que otro reporte; enlaza el canónico. |

El script siempre escribe `open`; los demás estados se actualizan a mano durante el triage.

## Qué NO incluir

- Secretos, tokens, credenciales, cookies o URLs con autenticación.
- Datos de clientes, correos, nombres o rutas personales (`/home/<usuario>/...`).
- Volcados de logs completos o archivos de configuración enteros.
- Bugs de producto, pedidos de features u opiniones sin una fricción observable.
- Incidentes de seguridad: usa el canal privado, no este repositorio.
- Reportes duplicados de una causa ya registrada.

Un reporte = un hecho. Si el problema tiene dos causas independientes, son dos archivos.
