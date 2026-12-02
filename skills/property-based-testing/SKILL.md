---
name: property-based-testing
description: "Diseño y revisión de pruebas basadas en propiedades (Property-Based Testing / PBT) sobre invariantes de negocio y matemáticas usando fast-check (TS/JS), Hypothesis (Python) y proptest (Rust) para eliminar el sesgo de camino feliz del AI slop. Usar cuando el usuario pida probar invariantes, casos borde complejos, serializadores, cálculos financieros, reglas de dominio, o fortalecer la capa 3 del pipeline de verificación."
metadata:
  added: "2026-12-02"
  updated: "2026-12-02"
  review-by: "2027-06-02"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Property-Based Testing (PBT)

Los modelos de lenguaje optimizan para el camino feliz (*happy path*) y los ejemplos obvios. Si el mismo agente elige los datos de prueba, omitirá los mismos casos borde que olvidó al implementar. Con *Property-Based Testing*, **el humano valida el oráculo (la propiedad)** y la máquina explora cientos de entradas aleatorias buscando falsificarla, reduciendo (*shrinking*) cualquier fallo al contraejemplo mínimo reproducible.

## Proceso (orden fijo)

1. **Extraer invariantes del contrato.** Identifica reglas que deben cumplirse para *cualquier* entrada válida: límites numéricos, conservación de totales, ordenamiento, idempotencia, redondeo o consistencia tras serializar.
2. **Elegir el patrón de propiedad.** Consulta `references/property-catalog.md` y selecciona el patrón adecuado (ida y vuelta, idempotencia, invariante, modelo de referencia, metamórfica, conmutatividad/asociatividad, monotonicidad o pruebas con estado).
3. **Construir generadores acotados al dominio válido.** Restringe los valores en la definición del generador (`fc.integer({ min: 1 })`, `st.integers(min_value=1)`, rangos en `proptest!`). Usa `fc.pre()` o `assume()` solo para relaciones entre argumentos difíciles de expresar por construcción; nunca filtres la mayoría del espacio de entradas.
4. **Ejecutar con suficientes corridas.** Mantén al menos el valor por defecto del framework (`numRuns: 100` en fast-check, `max_examples=100` en Hypothesis, casos por defecto en proptest) y súbelo en lógica crítica o corridas nocturnas.
5. **Fijar cada contraejemplo encontrado.** Cuando aparezca un fallo reducido por *shrinking*, conviértelo en un ejemplo explícito permanente de regresión antes de arreglar el código:
   - **fast-check:** opción `examples: [[...]]` en `fc.assert(prop, { examples: [...] })`.
   - **Hypothesis:** decorador `@example(...)` junto a `@given(...)`.
   - **proptest:** versionar en git la carpeta `proptest-regressions/`.
6. **Asegurar reproducibilidad de fallos.**
   - **fast-check:** registrar `seed` y `path` (y `replayPath` en pruebas con `fc.commands`) para reproducir fallos de CI.
   - **Hypothesis:** aprovechar la base local `.hypothesis/examples` y usar temporalmente `@reproduce_failure(...)` cuando un fallo ocurre en CI.
   - **proptest:** conservar `proptest-regressions/` en el repositorio para reejecutar fallos históricos antes de los nuevos aleatorios.

## Anti-patrones que invalidan una prueba PBT

| Anti-patrón | Por qué es AI slop | Corrección |
|---|---|---|
| **Oráculo espejo** | La propiedad copia la misma fórmula de la implementación; si el código tiene el bug, la propiedad también. | Expresa una relación independiente (modelo simple, propiedad inversa o conservación). |
| **Solo "no lanza excepción"** | Verifica ausencia de crash, pero acepta resultados incorrectos. | Afirma postcondiciones e invariantes sobre el valor devuelto y el estado. |
| **Generadores solo de camino feliz** | Excluyen `0`, negativos, listas vacías, duplicados, decimales límite o Unicode. | Incluye todo el dominio válido del contrato y mezcla casos extremos con ejemplos explícitos. |
| **Sobre-filtrado (`fc.pre` / `assume`)** | Descarta >50 % de entradas, vuelve lenta la suite o falla por exceso de descartes. | Genera directamente estructuras válidas combinando generadores (`map`/`flatMap`/`composite`). |

## Herramientas por ecosistema

| Ecosistema | Librería | Primitivas clave | Reproducibilidad y regresión |
|---|---|---|---|
| TypeScript / JS | **fast-check** | `fc.assert(fc.property(...))`, `fc.pre()`, `fc.commands()` + `fc.modelRun()` | `{ seed, path, numRuns, examples }` |
| Python | **Hypothesis** | `@given`, `st.*`, `assume()`, `@settings(max_examples=...)`, `RuleBasedStateMachine`, `@rule`, `@invariant` | `@example(...)`, `.hypothesis/examples`, `@reproduce_failure` |
| Rust | **proptest** | `proptest!`, `prop_assert!`, `prop_assert_eq!` | Carpeta `proptest-regressions/` versionada en git |

Antes de aprobar propiedades generadas por un agente, revísalas con `references/oracle-review-checklist.md`.

## Cuándo combinar con otros skills

- Complementa `mutation-testing`: una propiedad bien planteada suele matar múltiples mutantes sobrevivientes en lógica aritmética y de validación.
- Usa `adversarial-verification` para que el agente falsificador escriba propiedades desde el contrato sin leer la implementación.
- Ejecuta las propiedades rápidas en la **Capa 3** de `anti-slop-pipeline` y coordina qué módulos priorizar con `test-strategy`.

## Plantilla de salida

```markdown
# Propiedades propuestas: [módulo o función]

- **Contrato / fuente de invariantes**: [archivo, spec o regla de negocio]
- **Framework**: [fast-check | Hypothesis | proptest]

## Tabla de propiedades
| # | Invariante | Patrón | Generador (dominio) | Por qué podría fallar |
|---|---|---|---|---|
| 1 | Un descuento nunca aumenta el total | Monotonicidad | `precio >= 0`, `0 <= pct <= 100` | Signo invertido o overflow al redondear |

## Ejemplos de regresión fijados
- `[caso mínimo]` — [riesgo o bug histórico cubierto]

## Revisión humana requerida (oráculo)
- [ ] Ninguna propiedad reimplementa el código bajo prueba
- [ ] Los generadores cubren bordes válidos del dominio sin sobre-filtrado
```
