# Rúbrica de colocación

## 1. Ejes de riesgo

Cada eje se responde con una categoría; la categoría mapea a un tier. Se toma el máximo, nunca el promedio.

| Eje | Categorías → tier |
|---|---|
| Reversibilidad | desechable → L0 · git revert → L3 · restaurar backup → L5 · sin restauración → L8 · irreversible externo → L9 |
| Alcance | solo artefacto → L0 · solo tú → L3 · tus sistemas → L4 · otros/usuarios → L6 · producción/terceros → L8 |
| Datos | sintéticos → L0 · propios → L3 · personales → L7 · negocio real → L8 · secretos/dinero → L9 |
| Exposición | privado → L0 · repo público de test → L2 · compartido → L5 · producto público con usuarios → L6 · regulado/compromiso → L9 |

## 2. Techo de verificabilidad

No es un eje de riesgo: limita la autonomía.

| Verificabilidad | Perfil mínimo |
|---|---|
| Oráculo determinista completo | sin techo (el tier decide) |
| Verificación parcial | P1 |
| Solo juicio humano | P2 |
| Sin oráculo | P2 y revisión humana obligatoria |

## 3. Composición de sesión

Una secuencia de acciones bajas puede producir un efecto alto (*tier laundering*).

| Efecto | Tier | Peso |
|---|---|---|
| doc_edit | L1 | 1 |
| code_edit | L2 | 2 |
| commit_local | L3 | 2 |
| file_delete / external_write | L4 | 3 |
| push_shared / network_post | L5 | 4 |
| deploy | L7 | 6 |
| credential_change | L8 | 7 |
| delete_no_backup | L9 | 8 |

Acumulado: ≥12 → al menos L4; ≥24 → al menos L6; ≥40 → al menos L8.

## 4. Fórmula

```text
tier_efectivo = max(piso_proyecto, max(ejes), tier_declarado, tier_composicion)
si un eje es incierto → max(tier_efectivo, L5)
perfil = más_restrictivo(perfil(tier), techo(verificabilidad))
```

El `tier_declarado` solo puede subir el resultado; nunca bajarlo. Un metadato ausente no se adivina.

## 5. Disparadores de escalada

- 2 intentos fallidos.
- >N archivos tocados (N por proyecto).
- Superficie de seguridad: auth, cripto, permisos, secretos.
- Operación irreversible o comunicación externa.
- Deriva de alcance: MCP nuevo, dominio nuevo, permiso retirado.

## 6. Autoridad (error budgets)

- Inicio: 2. Máximo: 3.
- Tarea limpia: +1 cada 10 consecutivas (*slow-up*).
- Escape o incidente: -2 inmediato (*fast-down*).
- Techo por autoridad: 3→P0, 2→P1, 1→P2, 0→P3.
- No sube por tiempo; solo por evidencia en el ledger.

## 7. Ejemplos resueltos

| Tarea | Ejes | Tier | Perfil | Carril |
|---|---|---|---|---|
| Spike desechable | rev 0, alcance 0, datos 0, expo 0 | L0 | P0 | maker free |
| Script de backup personal | rev 1, alcance 1, datos 1, expo 0; commit_local | L3 | P1 | free + checker DeepSeek |
| Automatización que borra archivos | rev 1, alcance 2, datos 1; file_delete | L4 | P1 | free + deep-run + veto 24 h |
| PR a repo compartido | rev 1, alcance 2, expo 1; push_shared | L5 | P2 | DeepSeek + GPT-6-Luna |
| Web con usuarios | rev 2, alcance 3, datos 1, expo 2; push_shared | L6 | P2 | GPT-6-Luna + Grok |
| Migración con PII | rev 2, datos 2 | L7 | P3 | human-only + redacción |
| Cálculo de nómina | datos 4 (secretos/dinero) | L9 | P3 | human-only |
| Tarea sin oráculo | cualquier eje bajo; verificabilidad solo juicio | L1 | P2 | checker + revisión humana |

## 8. Qué no hacer

- No promediar ejes: el riesgo máximo domina.
- No confiar en el tier que declara el agente.
- No omitir la composición por mirar solo la acción actual.
- No bajar la autoridad por "buena racha" sin ledger.
