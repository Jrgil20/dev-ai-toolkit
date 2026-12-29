---
name: verification-metrics
description: "Medición empírica del rigor de verificación anti-slop mediante 4 métricas (mutation score en dominio, tasa de captura automática vs. humana, ratio de retrabajo/reverts en 7 días y tiempo de revisión enfocado al oráculo) con scripts reproducibles y ledger de escapes. Usar cuando el usuario quiera medir si el pipeline atrapa bugs antes de la revisión humana, detectar AI slop con datos o generar un reporte mensual de calidad."
metadata:
  added: "2026-12-02"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Métricas de Verificación Anti-Slop

Para dejar de evaluar la calidad "a ojo" y comprobar con datos si el rigor sube sin frenar la velocidad de entrega, mide estas **4 métricas** sobre tus últimos commits y Pull Requests.

## Las 4 métricas obligatorias

| # | Métrica | Cómo se mide | Objetivo | Script / Fuente |
|---|---|---|---|---|
| 1 | **Mutation Score en lógica de dominio** | Compara `mutation score` contra *code coverage* en módulos críticos. Cobertura 85 % + score 40 % indica tests falsos (*AI slop*). | **> 80 %** en dominio crítico | `mutation-testing/scripts/survivors-report.py` |
| 2 | **Tasa de captura automática vs. humana** | Porcentaje de bugs o desviaciones atrapados por el pipeline antes de que un humano abra el diff. | Tendencia creciente (meta operativa > 80 %) | `scripts/catch-rate.sh` sobre el ledger (`references/escape-ledger.md`) |
| 3 | **Ratio de retrabajo y reverts (7 días)** | Porcentaje de commits revertidos y proporción de pares `(commit, archivo)` re-tocados dentro de los 7 días siguientes (proxy a nivel de archivo). | Tendencia a la baja | `scripts/rework-rate.sh` |
| 4 | **Tiempo de revisión enfocado al oráculo** | Registro manual en CSV (`fecha,pr,min_contrato,min_implementacion`) y proporción `min_contrato / (min_contrato + min_implementacion)`. | Mayoría del tiempo en contrato/invariantes | Registro manual en PRs |

## Proceso (orden fijo)

1. **Mantener el ledger de escapes.** Cada bug o desviación detectado por el pipeline o por un humano en revisión se registra como una fila en el CSV descrito en `references/escape-ledger.md`.
2. **Calcular la tasa de captura automática y la deuda de trinquete.** Sustituye `SKILL_DIR` por la ruta real de este skill:
   ```bash
   SKILL_DIR="/ruta/a/verification-metrics"  # carpeta que contiene este SKILL.md
   bash "$SKILL_DIR/scripts/catch-rate.sh" docs/escape-ledger.csv --since 2026-11-01 --min-rate 70
   ```
   Toda fila detectada por `humano` con `regla_agregada=no` aparece como **deuda de trinquete**.
3. **Convertir cada captura humana en regla automática.** Por cada ítem en deuda de trinquete:
   - Agrega una regla determinista (Semgrep, fitness function o propiedad PBT) usando `architecture-fitness-functions` o `property-based-testing`.
   - Marca `regla_agregada=si` en el ledger para no volver a revisar ese patrón con ojos humanos.
4. **Medir retrabajo y reverts en ventana de 7 días.**
   ```bash
   SKILL_DIR="/ruta/a/verification-metrics"  # carpeta que contiene este SKILL.md
   bash "$SKILL_DIR/scripts/rework-rate.sh" --since 2026-11-01 --window 7
   ```
   El script reporta tanto la tasa de reverts como un **proxy de retrabajo a nivel de archivo** (excluyendo lockfiles, `CHANGELOG.md` y `CATALOG.md` por defecto).
5. **Contrastar cobertura vs. mutation score en dominio crítico.** Ejecuta `mutation-testing/scripts/survivors-report.py` sobre el reporte JSON más reciente y registra ambos porcentajes lado a lado.
6. **Registrar tiempo de revisión enfocado al oráculo.** Anota por PR en un CSV simple:
   ```csv
   fecha,pr,min_contrato,min_implementacion
   2026-12-01,#42,12,4
   ```
   Si el pipeline funciona bien, la revisión humana se concentra en dos preguntas: **¿es este el cambio correcto de negocio?** y **¿los contratos/propiedades reflejan lo que se pidió?**
7. **Emitir el reporte mensual.** Consolida las 4 métricas con la plantilla de salida y actualiza los umbrales trinquete del pipeline.

## Cuándo combinar con otros skills

- Usa `mutation-testing` para alimentar la Métrica 1 y `anti-slop-pipeline` (`--log`) para capturar evidencia de fallos por capa.
- Usa `architecture-fitness-functions` para cerrar la deuda de trinquete de la Métrica 2.

## Plantilla de salida

```markdown
# Reporte mensual de verificación: [repositorio] — [YYYY-MM]

| Métrica | Periodo anterior | Periodo actual | Objetivo | Estado |
|---|---:|---:|---:|---|
| Mutation Score (dominio crítico) | [XX%] | [XX%] | >80% | [OK/Alerta] |
| Captura automática vs. humana | [XX%] | [XX%] | >80% | [OK/Alerta] |
| Reverts / Proxy retrabajo (7d) | [X% / Y%] | [X% / Y%] | Descendente | [OK/Alerta] |
| Foco humano en oráculo | [XX%] | [XX%] | >70% | [OK/Alerta] |

## Capturas por capa
- L1 (Estática/Arquitectura): [N]
- L2 (Revisión IA/Grafo): [N]
- L3 (PBT/Mutación): [N]
- L4 (Integración real): [N]
- Humano (escapes): [N]

## Deuda de trinquete pendiente (`detectado_por=humano`, `regla_agregada=no`)
- `[id]` ([fecha]) — [descripción] -> acción propuesta: [regla Semgrep / fitness / PBT]

## Ajustes de trinquete para el próximo mes
- [ ] Nuevo umbral mínimo en pipeline: [valor]
- [ ] Reglas comprometidas a implementar: [N]
```

## Rutas de scripts

`SKILL_DIR` es la carpeta que contiene este `SKILL.md`: sustituye su valor por la ruta absoluta real (`~` no se expande entre comillas). Cada bloque la define porque cada comando se ejecuta en un shell nuevo.
