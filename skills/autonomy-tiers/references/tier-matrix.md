# Matriz de tiers y perfiles

## Taxonomía L0–L9 (contratos acumulativos)

Cada nivel hereda las puertas del anterior. La evidencia es el delta mínimo.

| Nivel | Contrato | Evidencia mínima | Autonomía |
|---|---|---|---|
| L0 Desechable | spike, prueba de concepto, script de un uso | que corra / que responda | total en zona efímera, sin red a sistemas reales |
| L1 Borrador | nota, doc, idea, resumen | hechos verificables citados + lectura barata | total; no publica fuera |
| L2 Prototipo | demo que corre una vez | comando reproducible + output esperado desde cero | total en repo desechable, sin credenciales |
| L3 Herramienta personal | la usas a diario; romperla cuesta minutos | lint + tests de caminos críticos + README + rollback git | rama; commit local con gates |
| L4 Automatización con efectos | corre sola o toca archivos/sistema fuera del repo | dry-run + idempotencia (2 corridas) + rollback probado + permisos mínimos | dry-run libre; primer efecto real aprobado; luego con tope |
| L5 Compartido | otros dependen o hay servicios externos | CI + contract tests + doc de operación + revisión IA con grafo | rama + PR; merge con gates y revisión |
| L6 Producto | usuarios reales, aunque sean pocos | E2E + PBT del dominio + mutación del diff + observabilidad + flag de rollback | staging libre; producción con ventana |
| L7 Datos reales/personales | PII, datos de negocio, secretos | L6 + clasificación de datos + mínimo privilegio + cifrado + retención + auditoría | human-only; sin datos crudos a modelos |
| L8 Dinero/crítico/seguridad | finanzas, auth, cripto, borrados masivos | mutation score alto + invariantes formales + threat model + falsificador independiente | humano aprueba plan y diff |
| L9 Irreversible/externo/legal | deploy público, pagos, contratos, terceros | ensayo en réplica + rollback probado + aprobación ligada al SHA | aprobación por ejecución; nunca autónomo |

## Perfiles operativos

| Perfil | Tiers | Revisión humana | Puertas acumulativas | Carril |
|---|---|---|---|---|
| P0 Exploración | L0–L2 | sin revisión rutinaria | lint, typecheck, existencia de paquetes, smoke run | maker free |
| P1 Herramienta | L3–L4 | por excepción; veto 24 h en L4 | P0 + fitness functions + CI/tests protegidos + EBT/PBT + Red-Green-Revert + integración real | maker free + checker DeepSeek en lote |
| P2 Compartido | L5–L6 | paquete de evidencia, 8–12 min | P1 + Capa 2 + testigo de contrato + mutación del diff + contract tests + E2E + checker de otra familia | maker pagado + checker cross-family |
| P3 Datos/Dinero/Legal | L7–L9 | aprobación de plan y diff por acto | P2 + holdout fuera del workspace + SAST/secretos + auditoría de superficie + aprobación ligada al SHA | human-only; modelo solo redactado |

## Aritmética de revisión

- Presupuesto diario: **30 minutos**.
- P2: 8 min (L5) o 12 min (L6); máximo **3 paquetes/día**.
- P3: 20–40 min por acto; consume el día y reduce la ingesta P2.
- Si la revisión crece con el volumen, el sistema está mal; no es falta de gente.

## Objeto de revisión (no es el código)

| Perfil | Qué firma el humano |
|---|---|
| P0 | nada |
| P1 | excepción o veto; resumen de 3 líneas + evidencia |
| P2 | paquete de 5 respuestas + reporte adversarial; diff opcional |
| P3 | plan, flujo de datos, impacto, rollback y SHA; código solo si hay experto |

**P2-light:** auto-aceptar con veto 24 h si ≤N líneas, sin superficie sensible, gates verdes y falsificador sin bloqueantes. **L8–L9 sin experto:** parkear o auditoría externa; nunca aprobar a ciegas.

## Regla de herencia

No se puede saltar un nivel: una tarea L6 exige todo L5, y L5 exige todo L4. Si una puerta no aplica, se documenta la excepción en el ledger; no se omite en silencio.
