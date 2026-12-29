# Carriles y cuotas

## 1. Inventario real (verificado 2026-12-09; disponibilidad a re-verificar)

- `opencode` v2.4.3; `agy` 1.5.27; `claude` CLI ausente; sin inferencia local.
- **Makers free (cuota 0):** `opencode/subq-savant-1.4-free` (especialista en contexto/primera revisión, **promoción hasta 13-dic-2026, vencida**; disponibilidad actual [NO VERIFICADO], verificar con `opencode models`), `opencode/mimo-v2.6-flash-free`, `opencode/nemotron-3.5-lightning-free`, `opencode/deepseek-v4.1-flash-free`.
- **OpenCode Go ($10):** `deepseek-v4.1-flash`, `kimi-k3`, `kimi-k3.1-pro`, `gpt-6-luna`, `glm-5.4`, `grok-4.7`, `qwen4-max`, `claude-haiku-5-5`.
- **agy / Google One ($20):** `gemini-4-neon-*`, `gemini-4-hydrogen-*`, `gemini-4-carbon-*`, `claude-opus-5-5-*`, `claude-sonnet-5-5-*`.
- `agy usage --json` expone ventanas de 5 h y semanales.

## 2. Política free-first

| Rol | Modelo | Uso | Regla |
|---|---|---|---|
| Exploración/contexto | SubQ Savant | mapeo de repos y docs largos | batch; timeout 120 s; fallback |
| Revisión primera pasada | SubQ Savant | breadth/recall | el veredicto final es DeepSeek/GPT-6 |
| Maker P0–P1 | SubQ solo con tests; Mimo/Nemotron fallback | implementación | no UI ni diffs quirúrgicos; timeout + 1 reintento |
| Checker P1 | DeepSeek v4.1 Flash | revisión en lote | 1 revisión por ~6 tareas |
| Maker P2 | DeepSeek / Kimi / GPT-6-Luna | implementación | P2 nace pagado por riesgo |
| Checker P2 | GPT-6-Luna / Grok / Kimi Pro | revisión por PR | familia distinta |
| Criterio P2/P3 | Gemini 4 / Claude 5.5 (agy) | planificación y verificación | en tandas, binario oficial |
| P3 | humano | aprobación por acto | modelo solo ve artefactos redactados |

## 3. Matriz maker → checker (familia distinta)

| Maker | Checker |
|---|---|
| SubQ Savant free | DeepSeek (P1) / GPT-6-Luna (P2); solo contexto/primera revisión |
| Mimo free | DeepSeek (P1) / GPT-6-Luna (P2) |
| Nemotron free | DeepSeek / GPT-6-Luna |
| DeepSeek free | **Kimi o GPT-6-Luna** (nunca DeepSeek) |
| DeepSeek pagado | GPT-6-Luna o Grok |
| Kimi | DeepSeek (P1) / GPT-6-Luna o Grok (P2) |
| GPT-6-Luna | Kimi Pro o Grok |
| Gemini | Claude Sonnet 5.5 |
| Claude | Gemini 4 Hydrogen |
| Humano (P3) | Claude Sonnet 5.5 + humano final |

**Escalada:** si el maker free falla 2 puertas o 2 intentos, sube a DeepSeek pagado; nunca directo a premium.

## 4. Reglas de cuota

- Agotamiento → `waiting_on_quota` hasta `resets_at + 30s`. Nunca auto-escalada de carril.
- **Volatilidad de free:** los modelos promocionales (“limited time”) se tratan como efímeros: fallback automático ante 429/5xx/retiro, sin estado, y degradación a Mimo/Nemotron si la aceptación cae por debajo del 70%.
- **SubQ Savant:** promoción vencida el 13-dic-2026 (disponibilidad actual [NO VERIFICADO]: verificar con `opencode models`); ~500 mensajes/día reportados, no “∞” de throughput. Timeout 120 s + 1 reintento + fallback; 5–10× más lento que GPT-6 y con tool calling intermitente. No es maker universal ni veredicto único.
- Concurrencia 1 por CLI; `agy` en tandas y con el binario oficial.
- Modelo por sesión completa, no por turno: cambiar de modelo destruye el caché de prompts (59–90% de ahorro).
- Pico OpenCode Go: DeepSeek 2× lun–vie 01:00–04:00 y 06:00–10:00 UTC. En pico: makers free o diferir.
- Medición: OpenUsage.sh (37 proveedores) + `agy usage --json`; `ccusage` solo si se añade Claude/Codex CLI.

## 5. ToS y datos

- Anthropic: tokens OAuth de consumo prohibidos en harnesss de terceros; solo binario oficial. Sin `claude` CLI, Claude se usa vía `agy`.
- Google/Antigravity: segunda infracción puede ser bloqueo permanente; nada de bucles agresivos ni rotación de cuentas.
- `AGY_ALLOW_OAUTH` es decisión del usuario; el agente no lo activa.
- DeepSeek permite entrenamiento → bloqueado en ≥L7. P3 human-only con redacción; sin datos crudos.

## 6. Terceras suscripciones

- **Kimi Code:** solo si OpenCode Go supera 80% de uso 2 semanas o la espera P0–P1 supera 6 h. Tope $50/mes.
- **ChatGPT:** solo si un benchmark de verificador demuestra mejor catch-rate que el checker actual.
- **Claude:** ya disponible vía `agy`; una suscripción aparte solo por créditos API/ZDR para P3.
- **Desborde esporádico:** API DeepSeek por token.

## 7. Supuestos a calibrar

Capacidades 40 unidades/día y 8 llamadas agy/día, tasa de fallback 20%, minutos por perfil y rate limits de los modelos free. Se miden en el piloto; no se presentan como hechos.

**Primera medición (2026-12-09):** 2 casos fáciles × 3 modelos → 6/6; no discrimina. DeepSeek dio el hallazgo más completo (incluyó el test tautológico), GPT-6-Luna fue el más rápido. Falta un caso de control sin defecto y casos sutiles antes de decidir el checker de P2 o una tercera suscripción.

**Segunda medición (2026-12-09):** 6 casos (control + auth + dinero + carrera + test que consagra el bug + `finally`) × 3 modelos → **18/18**, **0 falsos positivos** en el control, 303.232 tokens, 332 s, $0. Sigue sin discriminar. **SubQ:** 5/6 en la primera pasada por un timeout de 180 s en `finally`, **6/6 con reintento**; 100.844 tokens, ~501 s. Confirma su rol de explorador/primera revisión, no de maker universal.

## 8. Contexto NodoSapien (IA-first)

- Org de pruebas: mayoría de repos públicos; el *slop* estético se tolera.
- **Repo público de test → L2/P0, no P2.** Herramienta interna → L4/P1. Producto con usuarios → P2. Datos/dinero → P3.
- “Slop tolerado” no exime tests, secretos, datos ni seguridad.
- Repos genéricos: `NodoSapien/agent-work-os` (propuesto); skill en `dev-ai-toolkit`; config del nodo en local-only.
- Cada repo de proyecto: `AGENTS.md` con `tier_floor`, autonomía, gates y datos.
