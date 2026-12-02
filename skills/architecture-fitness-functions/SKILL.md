---
name: architecture-fitness-functions
description: "Codificación de decisiones arquitectónicas y patrones obligatorios como reglas deterministas que bloquean el build (dependency-cruiser, import-linter, ArchUnit, ArchUnitNET, Semgrep, ESLint, Ruff) para frenar la degradación estructural silenciosa del AI slop. Usar cuando el usuario quiera reforzar límites de capas Clean/Hexagonal, invariantes de endpoints, evitar atajos de agentes o convertir un bug hallado en revisión en una regla automática."
metadata:
  added: "2026-12-02"
  updated: "2026-12-02"
  review-by: "2027-06-02"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Architectural Fitness Functions

> **Regla de oro:** Si una regla arquitectónica solo está documentada en `AGENTS.md` o en un wiki y no está forzada por un script que rompa el build, los agentes de IA la romperán en cuanto el contexto crezca.

**"Lint the pattern, test the decision."** El riesgo silencioso al generar código a alto volumen es la degradación estructural: el código compila y los tests pasan, pero se rompen límites entre capas, se omiten verificaciones de sesión o se propaga un atajo a veinte archivos en una tarde. Las *fitness functions* convierten esas decisiones en pruebas unitarias de arquitectura ejecutadas en segundos.

## Proceso (orden fijo)

1. **Listar las decisiones arquitectónicas no negociables.**
   - Límites de capas (p. ej. `domain` no importa `infrastructure` ni `application`; `application` no importa `infrastructure`; sin ciclos).
   - Invariantes de endpoints (autenticación/sesión al inicio del handler, validación de entrada sin casteos crudos, validación/DTO de salida).
   - Manejo de errores (prohibir bloques `catch`/`except` vacíos o silenciosos, exigir mapeo de errores en fronteras).
   - Dependencias prohibidas (clientes HTTP directos fuera de adaptadores, acceso directo a DB desde controladores).
2. **Elegir la herramienta de enforcement por decisión.** Consulta la matriz siguiente y los ejemplos en `references/rules-by-stack.md`.
3. **Escribir cada regla junto con sus fixtures de prueba.** Toda regla custom (en especial Semgrep) se entrega con un caso positivo (`ruleid: <id>`) que demuestra que **dispara** y un caso negativo (`ok: <id>`) que demuestra que **no produce falsos positivos**.
4. **Conectar la regla como bloqueo en Capa 1.** La regla debe devolver código de salida distinto de cero en CI y en el hook local (Capa 1 de `anti-slop-pipeline`) para que el agente se autocorrija en el mismo ciclo.
5. **Aplicar el efecto trinquete *bug-to-rule*.** Cada vez que un humano detecte manualmente una desviación estructural o un patrón repetido de *AI slop* en revisión:
   - Arregla el defecto.
   - Escribe la regla determinista que lo habría bloqueado.
   - Agrega el fragmento defectuoso como fixture `ruleid:` para garantizar que no vuelva a pasar.
   - Registra el evento en el ledger de `verification-metrics` con `regla_agregada=si`.

## Matriz de herramientas por ecosistema

| Decisión arquitectónica | TypeScript / JS | Python | Java / C# | Multi-lenguaje |
|---|---|---|---|---|
| Límites de capas y ciclos | **dependency-cruiser** (`assets/dependency-cruiser.cjs`), `eslint-plugin-boundaries`, ESLint `no-restricted-imports` | **import-linter** (`assets/importlinter.ini`) | **ArchUnit** (Java), **ArchUnitNET** (C#) | — |
| APIs / módulos prohibidos | ESLint `no-restricted-imports` | **Ruff** (`TID251` / `flake8-tidy-imports.banned-api`) | ArchUnit / ArchUnitNET | **Semgrep** |
| Invariantes de código (handlers, `catch` vacíos, casteos crudos, DTOs) | ESLint custom / **Semgrep** | Ruff / **Semgrep** | Error Prone / Roslyn / **Semgrep** | **Semgrep** (`assets/semgrep/`) |

## Plantillas incluidas en este skill

- Capas TS/JS: `assets/dependency-cruiser.cjs`
- Capas Python: `assets/importlinter.ini`
- Reglas Semgrep con fixtures emparejados (mismo nombre base para `semgrep --test`):
  - `assets/semgrep/no-empty-catch.yaml` y `assets/semgrep/no-empty-catch.ts`
  - `assets/semgrep/handler-requires-session.yaml` y `assets/semgrep/handler-requires-session.ts`
  - `assets/semgrep/py-silent-except.yaml` y `assets/semgrep/py-silent-except.py`
  - `assets/semgrep/ts-unvalidated-body-cast.yaml` y `assets/semgrep/ts-unvalidated-body-cast.ts`
- Snippets adicionales (ArchUnit, ArchUnitNET, ESLint, Ruff) y comandos de ejecución: `references/rules-by-stack.md`.

## Cuándo combinar con otros skills

- Traduce los principios conceptuales de `clean-architecture` y `ddd-patterns` en checks ejecutables con este skill.
- Ejecuta todas las reglas en la **Capa 1** de `anti-slop-pipeline` (feedback en segundos antes de gastar tiempo en tests pesados).
- Cierra el ciclo de deuda de trinquete registrado en `verification-metrics` convirtiendo hallazgos humanos en reglas de esta capa.

## Plantilla de salida

```markdown
# Catálogo de Fitness Functions: [servicio o repositorio]

| # | Decisión arquitectónica | Regla | Herramienta | Fixture / Prueba | Capa |
|---|---|---|---|---|---|
| 1 | `domain` no depende de `infrastructure` | `domain-no-infra` | dependency-cruiser | `depcruise --config .dependency-cruiser.cjs src` | L1 |
| 2 | Todo handler HTTP exige sesión al inicio | `handler-requires-session` | Semgrep | `assets/semgrep/handler-requires-session.ts` | L1 |

## Reglas derivadas de hallazgos humanos (bug-to-rule)
- `[ID de bug o PR]` -> regla `[id]` agregada con fixture reproducible.

## Verificación en pipeline
- [ ] Reglas verificadas con casos positivos y negativos
- [ ] Conectadas en Capa 1 con salida no-cero ante violaciones
```
