# Testcontainers por stack y patrones de velocidad

Snippets verificados para ejecutar PostgreSQL real en pruebas de integración sin mockear repositorios ni drivers SQL.

## 1. TypeScript / Node.js (`@testcontainers/postgresql`)

```ts
import { PostgreSqlContainer, StartedPostgreSqlContainer } from "@testcontainers/postgresql";
import { Client } from "pg";

let container: StartedPostgreSqlContainer;
let client: Client;

beforeAll(async () => {
  container = await new PostgreSqlContainer("postgres:16-alpine")
    .withDatabase("test_db")
    .withUsername("test_user")
    .withPassword("test_password")
    .start();

  client = new Client({ connectionString: container.getConnectionUri() });
  await client.connect();
  // Ejecutar migraciones reales aquí una sola vez por suite
}, 60_000);

afterAll(async () => {
  await client?.end();
  await container?.stop();
});
```

Para reutilizar el contenedor en desarrollo local, agrega `.withReuse()` en el builder, **omite** `container.stop()` en `afterAll` (detenerlo anula la reutilización) y crea `~/.testcontainers.properties` con:

```properties
testcontainers.reuse.enable=true
```

## 2. Python (`testcontainers-python`)

```python
import pytest
import sqlalchemy
from testcontainers.postgres import PostgresContainer

@pytest.fixture(scope="session")
def db_engine():
    with PostgresContainer("postgres:16-alpine") as postgres:
        engine = sqlalchemy.create_engine(postgres.get_connection_url())
        # Ejecutar migraciones (p. ej. Alembic) una vez por sesión
        yield engine
        engine.dispose()

@pytest.fixture()
def db_conn(db_engine):
    # Aislamiento rápido mediante transacción con rollback por test
    with db_engine.connect() as conn:
        tx = conn.begin()
        yield conn
        tx.rollback()
```

## 3. Java (JUnit 5 + Testcontainers)

```java
import org.junit.jupiter.api.Test;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

@Testcontainers
class OrderRepositoryIntegrationTest {

    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:16-alpine");

    @Test
    void persistsAndQueriesOrder() {
        String jdbcUrl = postgres.getJdbcUrl();
        // Aplicar Flyway/Liquibase y probar el repositorio real contra jdbcUrl
    }
}
```

## 4. Go (`testcontainers-go`)

```go
package repository_test

import (
	"context"
	"testing"

	"github.com/testcontainers/testcontainers-go"
	"github.com/testcontainers/testcontainers-go/modules/postgres"
)

func TestPostgresIntegration(t *testing.T) {
	ctx := context.Background()
	pg, err := postgres.Run(ctx,
		"postgres:16-alpine",
		postgres.WithDatabase("testdb"),
		postgres.WithUsername("postgres"),
		postgres.WithPassword("password"),
		postgres.BasicWaitStrategies(),
	)
	if err != nil {
		t.Fatalf("failed to start container: %v", err)
	}
	t.Cleanup(func() {
		_ = testcontainers.TerminateContainer(pg)
	})

	connStr, err := pg.ConnectionString(ctx, "sslmode=disable")
	if err != nil {
		t.Fatalf("failed to get connection string: %v", err)
	}
	_ = connStr
}
```

## Estrategias de aislamiento rápido

1. **Un contenedor por suite:** comparte el contenedor a nivel de archivo o sesión; nunca levantes Docker por cada test individual.
2. **Transacción con rollback:** abre una transacción antes del test y haz rollback al finalizar (milisegundos).
3. **TRUNCATE dirigido:** si el código bajo prueba gestiona sus propias transacciones (`COMMIT`), trunca solo las tablas mutadas con `TRUNCATE ... RESTART IDENTITY CASCADE`.
4. **Esquema por worker:** en corridas paralelas, asigna un `SCHEMA` distinto por worker (`SET search_path TO worker_N`).
