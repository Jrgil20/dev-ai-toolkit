---
name: adversarial-verification
description: "Separación de contexto entre agente implementador y agente falsificador adversarial en sesión limpia, con bloqueo criptográfico de contratos y tests de aceptación (oráculos) para evitar puntos ciegos compartidos y AI slop. Usar cuando el usuario quiera validar una implementación crítica con un agente independiente, bloquear tests de contrato antes de codificar, o ejecutar una revisión adversarial de un diff."
metadata:
  added: "2026-12-02"
  updated: "2026-12-28"
  review-by: "2027-12-28"
  volatility: "conceptual"
  status: "active"
  lang: "es"
  origin: "own"
---

# Verificación Adversarial y Separación de Contexto

Si el mismo agente, en la misma sesión y con el mismo prompt, escribe la implementación y los tests, ambos heredan exactamente las mismas suposiciones erróneas y malentendidos del requerimiento. Separar los roles y **bloquear el oráculo** antes de implementar obliga a que la implementación se demuestre contra un criterio independiente.

## Proceso (orden fijo)

1. **El humano define el contrato.** Antes de generar implementación, documenta el contrato ejecutable usando la plantilla de `references/contract-template.md` (esquemas OpenAPI/Zod/tipos, invariantes, casos borde y criterios de aceptación).
2. **El humano bloquea el oráculo.** Registra los hashes SHA-256 del contrato y de los tests de aceptación/contrato con `scripts/oracle-lock.sh` (sustituye `/ruta/a/adversarial-verification` por la ruta real de este skill):
   ```bash
   SKILL_DIR="/ruta/a/adversarial-verification"  # carpeta que contiene este SKILL.md
   bash "$SKILL_DIR/scripts/oracle-lock.sh" lock specs/orders.md tests/contracts/
   ```
3. **Agente A (Implementador) escribe la solución.** Trabaja únicamente para cumplir el contrato y los tests bloqueados. **Tiene prohibido modificar cualquier archivo incluido en `.oracle-lock`.**
4. **Agente B (Falsificador) ataca en contexto limpio.** Inicia una sesión nueva sin acceso al razonamiento, transcript ni tests unitarios escritos por A:
   - Entrégale **únicamente** el contrato, la firma pública (y opcionalmente el diff aislado).
   - Usa el prompt de `references/falsifier-prompt.md` o el subagente `falsifier` (`adapters/claude-code/agents/falsifier.md`).
   - Elige el modo según riesgo para evitar complacencia sin frenar cambios rutinarios:
     - **`exhaustivo`** (dominio crítico: `auth`, `pagos`, permisos, contratos públicos): ataca todos los vectores aplicables del catálogo.
     - **`muestreo`** (cambios rutinarios): selecciona al azar `K` vectores aplicables (por defecto `3`) registrando la semilla y los vectores elegidos en el reporte, y usa semillas aleatorias nuevas en PBT para que A no pueda anticipar qué ángulo se auditará.
   - Cuando sea posible, ejecuta a B con un **modelo distinto** al que usó A para evitar puntos ciegos compartidos (ver skills `agy` y `opencode`).
5. **Entrega del falsificador.** B devuelve uno de dos resultados verificables:
   - Tests nuevos que **fallan** demostrando violación del contrato (sin editar código de producción ni archivos bloqueados).
   - `"No logré falsificar"` acompañado de la lista concreta de vectores de ataque probados y verificados.
6. **Triaje de hallazgos.**
   - **Defecto real en la implementación:** devuelve el test fallido al Agente A para que corrija el código de producción sin tocar el test.
   - **Ambigüedad en el contrato:** el humano decide el comportamiento esperado, actualiza el contrato y vuelve a ejecutar `oracle-lock.sh lock`.
7. **Verificación automática en CI y gobernanza.**
   - Ejecuta `verify` en la **Capa 1** del pipeline para fallar inmediatamente si algún archivo bloqueado fue alterado, eliminado o agregado sin autorización. También falla (código 2) si el manifiesto está vacío o su primera línea no es la cabecera `# oracle-lock v1`:
     ```bash
     SKILL_DIR="/ruta/a/adversarial-verification"  # carpeta que contiene este SKILL.md
     bash "$SKILL_DIR/scripts/oracle-lock.sh" verify
     ```
   - Complementa el bloqueo en GitHub protegiendo las rutas de contratos y tests de aceptación con `.github/CODEOWNERS` para exigir aprobación humana ante cualquier cambio en el oráculo.

## Reglas no negociables del bloqueo de oráculo

- El agente implementador **nunca** regenera `.oracle-lock` para hacer pasar una verificación.
- El agente falsificador **nunca** edita código de producción ni archivos bloqueados; solo escribe tests adversariales en una ruta de pruebas designada.
- Si un test de contrato está mal planteado, el agente se detiene y reporta la discrepancia al humano.

## Cuándo combinar con otros skills

- Pide al falsificador que exprese sus ataques como propiedades usando `property-based-testing` o que revise sobrevivientes de `mutation-testing`.
- Usa `agy` u `opencode` para correr el agente falsificador con un modelo diferente al del implementador.
- Conecta `scripts/oracle-lock.sh verify` como check obligatorio en la **Capa 1** de `anti-slop-pipeline`.

## Plantilla de salida

```markdown
# Reporte de falsificación: [módulo o cambio]

- **Contrato verificado**: [ruta al contrato / OpenAPI / spec]
- **Contexto del falsificador**: limpio (sin razonamiento ni tests de A)
- **Modelo usado**: [modelo B] (implementador A: [modelo A])
- **Resultado**: [FALSIFICADO (N fallos) | NO LOGRÉ FALSIFICAR]

## Fallos demostrados (si aplica)
| # | Vector de ataque | Cláusula del contrato violada | Test reproducible | Severidad |
|---|---|---|---|---|
| 1 | Descuento del 100% con decimales | Invariante #2 (total >= 0) | `tests/adversarial/pricing.adv.test.ts` | Alta |

## Vectores probados sin fallo
- [lista de categorías atacadas: límites, nulos, concurrencia/idempotencia, autorización, precisión, orden]

## Triaje requerido
- [ ] Bugs reales devueltos al implementador A
- [ ] Ambigüedades escaladas al humano para actualizar contrato y re-bloquear `.oracle-lock`
```

## Rutas de scripts

`SKILL_DIR` es la carpeta que contiene este `SKILL.md` (por ejemplo `~/.claude/skills/adversarial-verification`, o `skills/adversarial-verification` en este repo). Defínela en la primera línea de cada comando: cada uno se ejecuta en un shell nuevo.
