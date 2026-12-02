# Plantilla de contrato verificable

Completa este documento (o su equivalente en OpenAPI / Zod / JSON Schema) **antes** de que el agente implementador escriba código y bloquéalo con `oracle-lock.sh lock`.

```markdown
# Contrato: [Nombre del módulo / endpoint / caso de uso]

## 1. Propósito de negocio
[Qué resuelve y qué queda explícitamente fuera de alcance.]

## 2. Firma pública / interfaz
- **Entrada** (tipos, esquema Zod/OpenAPI, rangos válidos):
  - `campo_a`: tipo, obligatorio/opcional, restricciones
- **Salida** (DTO validado, códigos HTTP o tipo de retorno):
  - Éxito: ...
  - Errores tipados esperados: `ERR_CODE` -> condición exacta

## 3. Invariantes no negociables
1. [Ej. El saldo de la cuenta nunca puede quedar < 0.]
2. [Ej. Dos llamadas con la misma `Idempotency-Key` devuelven el mismo resultado y generan un único efecto.]
3. [Ej. Ningún endpoint retorna datos de otro tenant.]

## 4. Casos borde obligatorios
- Valores límite: `0`, negativos, máximo permitido, precisión decimal/redondeo.
- Colecciones vacías, de 1 elemento, con duplicados o desordenadas.
- Fallos parciales de dependencias o timeouts.

## 5. Propiedades candidatas (PBT)
- [Ej. Round-trip de serialización.]
- [Ej. Monotonicidad de descuentos.]

## 6. Archivos bloqueados como oráculo
- `specs/<modulo>.md`
- `tests/contracts/<modulo>.contract.*`
```
