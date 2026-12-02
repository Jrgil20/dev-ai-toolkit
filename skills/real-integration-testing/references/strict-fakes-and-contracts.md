# Fakes estrictos y Contract Testing

Cuando una frontera externa (pasarela de pagos, proveedor de correo/SMS) no puede levantarse en Docker durante cada corrida, evita los mocks ad-hoc y usa un **fake estricto compartido** verificado con la **misma suite de contrato** que el adaptador real.

## 1. Fake estricto en TypeScript (Proxy que falla en métodos no implementados)

En lugar de mocks que devuelven `undefined` silenciosamente, envuelve el fake en un `Proxy` que lance error real ante cualquier propiedad o método no implementado:

```ts
export function createStrictFake<T extends object>(impl: Partial<T>, name: string): T {
  return new Proxy(impl as T, {
    get(target, prop, receiver) {
      if (prop === "then") return undefined; // evitar que JS trate el Proxy como Promise
      if (!(prop in target)) {
        throw new Error(`StrictFake(${name}): método o propiedad '${String(prop)}' no implementado`);
      }
      return Reflect.get(target, prop, receiver);
    },
  });
}
```

## 2. Fake estricto en Python

Prefiere una clase explícita que implemente el puerto y lance `NotImplementedError` en operaciones no soportadas, o si usas `unittest.mock`, impón validación estricta de firma y atributos con `create_autospec(..., spec_set=True, instance=True)`:

```python
from unittest.mock import create_autospec

class PaymentGatewayPort:
    def charge(self, amount_cents: int, idempotency_key: str) -> str:
        raise NotImplementedError

strict_double = create_autospec(PaymentGatewayPort, spec_set=True, instance=True)
# Llamar un método inexistente o con firma incorrecta lanza AttributeError / TypeError real.
```

## 3. Suite de contrato compartida (fake + adaptador real)

Define **una única función de suite** que recibe cualquier implementación del puerto y verifica sus postcondiciones, errores e idempotencia. Ejecútala:
- En cada commit (Capa 3) contra el **fake estricto**.
- En CI / integración (Capa 4) contra el **adaptador real** (en sandbox del proveedor o contenedor).

Si el comportamiento real cambia y el fake se queda obsoleto, la suite de contrato detecta la deriva de inmediato.

## 4. Contract Testing entre servicios

### OpenAPI Diff (`oasdiff`) — Schema-driven

Bloquea cambios incompatibles comparando el esquema de la rama base contra la rama actual:

```bash
oasdiff breaking base-openapi.yaml head-openapi.yaml --fail-on ERR
```

- `ERR`: cambio incompatible confirmado (falla CI con `--fail-on ERR`).
- `WARN`: cambio potencialmente incompatible que requiere revisión.

### Pact — Consumer-driven

1. Cada consumidor escribe pruebas de interacción y publica el archivo Pact en un **Pact Broker**.
2. El proveedor ejecuta la verificación de Pact en CI contra su servidor real (o en contenedor) y bloquea el despliegue si rompe alguna expectativa de un consumidor activo.

## 5. Entornos efímeros (opcional)

Para arquitecturas de microservicios donde levantar todos los vecinos en Docker local no escala, evalúa sandboxes efímeros sobre Kubernetes (como **Signadot** o **Testkube**) que enrutan el tráfico de la suite de prueba hacia la versión candidata del servicio sin duplicar todo el clúster.
