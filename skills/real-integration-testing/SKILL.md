---
name: real-integration-testing
description: "Pruebas de integración reales contra infraestructura efímera (Testcontainers, Docker local), fakes estrictos con contract tests compartidos y validación de contratos API (OpenAPI oasdiff, Pact) bajo la política cero mocks por defecto para combatir el AI slop. Usar cuando el usuario escriba tests de repositorios/DB/colas, detecte sobre-mockeo generado por IA, o implemente la capa 4 del pipeline de verificación."
metadata:
  added: "2026-12-02"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Pruebas de Integración Reales (Cero Mocks por Defecto)

Los agentes de IA tienden a sobre-mockear todas las dependencias: terminan probando que el framework de mocks devuelve lo que ellos mismos configuraron, en lugar de verificar que el backend funciona con PostgreSQL, colas o APIs reales. La política por defecto es **cero mocks**: usa contenedores efímeros reales para infraestructura propia y *fakes* estrictos respaldados por contract tests en fronteras externas.

## Matriz de decisión: ¿cuándo se permite un doble?

| Dependencia | Política | Mecanismo recomendado |
|---|---|---|
| Base de datos propia, repositorios, migraciones, colas, caché | **Nunca mockear** | Contenedor efímero real (**Testcontainers** o Docker Compose local). |
| Reloj del sistema, UUIDs, aleatoriedad | **Inyectar** | Interfaz determinista (`Clock`, generador inyectado) en el puerto. |
| API externa de pago o con rate-limit en la frontera | **Fake estricto + contract test** | Harness único compartido que lanza error real en métodos no implementados + suite de contrato contra fake y adaptador real. |
| Microservicio vecino propio | **Contract testing + sandbox** | `oasdiff breaking` (OpenAPI) o **Pact**; entornos efímeros opcionales (Signadot, Testkube). |

## Proceso (orden fijo)

1. **Auditar el nivel actual de mocks.** Ejecuta `scripts/mock-audit.sh` sobre el diff o el repositorio para identificar archivos marcados como `MOCK-HEAVY` (sustituye `SKILL_DIR` por la ruta real de este skill):
   ```bash
   SKILL_DIR="/ruta/a/real-integration-testing"  # carpeta que contiene este SKILL.md
   bash "$SKILL_DIR/scripts/mock-audit.sh" --base origin/main
   bash "$SKILL_DIR/scripts/mock-audit.sh" --strict --max-mocks 5
   ```
2. **Levantar infraestructura real con Testcontainers.** Configura un contenedor real por tecnología (PostgreSQL, Redis, Kafka, RabbitMQ) siguiendo `references/testcontainers-by-stack.md`:
   - **TypeScript / Node.js:** `@testcontainers/postgresql` (`PostgreSqlContainer`, `getConnectionUri()`, `.withReuse()`).
   - **Python:** `testcontainers.postgres` (`PostgresContainer`, `get_connection_url()`).
   - **Java:** `@Testcontainers`, `@Container`, `PostgreSQLContainer`.
   - **Go:** `github.com/testcontainers/testcontainers-go/modules/postgres` (`postgres.Run`, `ConnectionString`).
3. **Mantener la velocidad sin sacrificar realismo.**
   - Arranca **un solo contenedor por suite** (no por test individual).
   - Aísla cada caso mediante **rollback de transacción** o `TRUNCATE` rápido, o usa un **esquema por worker** en ejecución paralela.
   - Habilita reutilización local de contenedores (`testcontainers.reuse.enable=true` en `~/.testcontainers.properties` cuando el lenguaje lo soporta).
4. **Reemplazar mocks de fronteras externas por *fakes* estrictos.** Cuando una dependencia externa no pueda correr en contenedor, implementa un único *fake* estricto compartido donde cualquier método no implementado lance error explícito (nunca `undefined` ni `MagicMock` permisivo) y ejecuta la **misma suite de contrato** contra el fake y contra el adaptador real. Ver `references/strict-fakes-and-contracts.md`.
5. **Validar contratos entre servicios.**
   - **OpenAPI (schema-driven):** bloquea cambios incompatibles con `oasdiff breaking base.yaml head.yaml --fail-on ERR`.
   - **Pact (consumer-driven):** verifica expectativas de consumidores reales contra el proveedor en CI.
   - **Entornos efímeros (opcional):** herramientas como Signadot o Testkube permiten correr la suite contra servicios vecinos reales en Kubernetes antes del merge.
6. **Conectar a la Capa 4 del pipeline.** Integra las suites con Testcontainers y `oasdiff` en la **Capa 4** de `anti-slop-pipeline` (y opcionalmente `mock-audit.sh --base origin/main` en Capa 1 o 3).

## Cuándo combinar con otros skills

- Reemplaza los dobles excesivos sugeridos en implementaciones rápidas aplicando `test-strategy` junto con este skill.
- Ejecuta los tests de integración reales en la **Capa 4** de `anti-slop-pipeline` tras superar las capas rápidas (1–3).
- Bloquea los tests de contrato y especificaciones OpenAPI con `adversarial-verification` (`adversarial-verification/scripts/oracle-lock.sh`) para que el agente no modifique el contrato al corregir fallos.

## Plantilla de salida

```markdown
# Plan de integración real: [servicio o módulo]

- **Auditoría de mocks**: [N] archivos revisados, [M] marcados `MOCK-HEAVY`
- **Infraestructura en contenedores**: [PostgreSQL / Redis / Kafka / ...]

## Reemplazos planificados
| Archivo actual | Dependencia mockeada | Reemplazo real | Estrategia de aislamiento |
|---|---|---|---|
| `tests/orders.test.ts` | `OrderRepo` (jest.mock) | `PostgreSqlContainer` | Rollback por test |

## Fakes estrictos y contratos
- **Frontera externa**: [servicio] -> fake estricto en `[ruta]` + contract test compartido
- **Contrato API**: `oasdiff breaking base.yaml head.yaml --fail-on ERR` / Pact

## Criterios de salida (Capa 4)
- [ ] Cero mocks en repositorios y queries de DB propia
- [ ] Suite pasa contra contenedor efímero limpio en CI
```

## Rutas de scripts

`SKILL_DIR` es la carpeta que contiene este `SKILL.md`: sustituye su valor por la ruta absoluta real (`~` no se expande entre comillas). Cada bloque la define porque cada comando se ejecuta en un shell nuevo.
