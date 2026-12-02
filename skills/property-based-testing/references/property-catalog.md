# Catálogo de patrones de propiedades para backend

Cada patrón resuelve un tipo de invariante sin replicar la implementación bajo prueba.

## 1. Ida y vuelta (*Round-trip*)

Codificar y decodificar (o serializar y deserializar) preserva la información esencial: `decode(encode(x)) == x`.

- **Caso backend:** serializadores JSON/Protobuf, tokens de cursor de paginación, parsers de DTOs.
- **TypeScript (`fast-check`):**
  ```ts
  import fc from "fast-check";

  fc.assert(
    fc.property(
      fc.record({ offset: fc.nat(100_000), limit: fc.integer({ min: 1, max: 100 }) }),
      (cursor) => {
        expect(decodeCursor(encodeCursor(cursor))).toEqual(cursor);
      }
    ),
    { numRuns: 200 }
  );
  ```
- **Python (`Hypothesis`):**
  ```python
  from hypothesis import given, strategies as st

  @given(offset=st.integers(min_value=0, max_value=100_000), limit=st.integers(min_value=1, max_value=100))
  def test_cursor_round_trip(offset, limit):
      cursor = Cursor(offset=offset, limit=limit)
      assert decode_cursor(encode_cursor(cursor)) == cursor
  ```
- **Rust (`proptest`):**
  ```rust
  use proptest::prelude::*;

  proptest! {
      #[test]
      fn cursor_round_trip(offset in 0u64..100_000, limit in 1u32..=100) {
          let cursor = Cursor { offset, limit };
          prop_assert_eq!(decode_cursor(&encode_cursor(&cursor)).unwrap(), cursor);
      }
  }
  ```

## 2. Idempotencia

Aplicar la misma operación una o varias veces produce el mismo resultado o estado final: `f(f(x)) == f(x)`.

- **Caso backend:** handlers con clave de idempotencia (`Idempotency-Key`), upserts, normalización de emails o slugs.
- **TypeScript (`fast-check`):**
  ```ts
  fc.assert(
    fc.property(fc.string(), (raw) => {
      const once = normalizeSlug(raw);
      expect(normalizeSlug(once)).toBe(once);
    })
  );
  ```
- **Python (`Hypothesis`):**
  ```python
  @given(key=st.uuids(), amount=st.integers(min_value=1, max_value=10_000))
  def test_charge_idempotent(key, amount):
      repo = InMemoryLedger()
      first = apply_charge(repo, str(key), amount)
      second = apply_charge(repo, str(key), amount)
      assert first == second
      assert repo.count() == 1
  ```

## 3. Preservación de invariantes

Una condición de negocio nunca se viola independientemente de los datos procesados.

- **Casos backend:**
  - El saldo nunca es negativo tras un retiro válido (o falla con error de dominio y conserva el saldo anterior).
  - La suma de partes redondeadas (split de factura en centavos) siempre coincide exactamente con el total original.
- **Python (`Hypothesis`):**
  ```python
  @given(total_cents=st.integers(min_value=0, max_value=10_000_000), parts=st.integers(min_value=1, max_value=50))
  def test_split_preserves_total(total_cents, parts):
      shares = split_amount(total_cents, parts)
      assert len(shares) == parts
      assert sum(shares) == total_cents
      assert max(shares) - min(shares) <= 1
  ```
- **Rust (`proptest`):**
  ```rust
  proptest! {
      #[test]
      fn split_preserves_total(total in 0u64..10_000_000, parts in 1usize..=50) {
          let shares = split_amount(total, parts);
          prop_assert_eq!(shares.len(), parts);
          prop_assert_eq!(shares.iter().sum::<u64>(), total);
      }
  }
  ```

## 4. Monotonicidad

Cambiar una entrada en una dirección nunca mueve la salida en la dirección contraria.

- **Caso backend:** "un descuento válido nunca aumenta el total", "un impuesto mayor nunca reduce el importe final".
- **TypeScript (`fast-check`):**
  ```ts
  fc.assert(
    fc.property(
      fc.integer({ min: 0, max: 1_000_000 }),
      fc.integer({ min: 0, max: 100 }),
      fc.integer({ min: 0, max: 100 }),
      (subtotalCents, d1, d2) => {
        const low = Math.min(d1, d2);
        const high = Math.max(d1, d2);
        expect(applyDiscount(subtotalCents, high)).toBeLessThanOrEqual(applyDiscount(subtotalCents, low));
        expect(applyDiscount(subtotalCents, high)).toBeGreaterThanOrEqual(0);
      }
    ),
    { examples: [[0, 0, 100], [1, 50, 100]] }
  );
  ```

## 5. Oráculo / modelo de referencia

Comparar una implementación optimizada (caché, índice, algoritmo en streaming, consulta SQL compleja) contra un modelo trivial pero obviamente correcto sobre la misma entrada.

- **Caso backend:** paginación por cursor devuelve exactamente todos los elementos de la colección ordenada, sin duplicados ni omisiones.
- **Python (`Hypothesis`):**
  ```python
  @given(items=st.lists(st.integers(), max_size=60), page_size=st.integers(min_value=1, max_value=15))
  def test_cursor_pagination_matches_full_list(items, page_size):
      expected = sorted(items)
      collected, cursor = [], None
      while True:
          page, cursor = fetch_page(expected, page_size, cursor)
          collected.extend(page)
          if cursor is None:
              break
      assert collected == expected
  ```

## 6. Propiedades metamórficas

No se conoce el resultado exacto de `f(x)`, pero sí cómo cambia al transformar `x`.

- **Caso backend:** agregar un filtro más restrictivo nunca devuelve *más* resultados que la consulta sin ese filtro (`count(query + filter) <= count(query)`); escalar precios por 2 duplica el subtotal sin redondeo intermedio.

## 7. Conmutatividad y asociatividad

El orden de entrada o agrupación no altera el resultado.

- **Caso backend:** calcular el subtotal de un carrito no depende del orden de sus ítems; fusionar permisos de roles cumple `merge(A, B) == merge(B, A)` y `merge(merge(A, B), C) == merge(A, merge(B, C))`.

## 8. Pruebas con estado (*Stateful / Model-Based*)

Verifica secuencias arbitrarias de comandos sobre una máquina de estados (cuenta bancaria, carrito, inventario, caché) contrastando contra un modelo simple tras cada paso.

- **TypeScript (`fast-check`):** `fc.commands([...])` + `fc.modelRun(() => ({ model, real }), cmds)`.
- **Python (`Hypothesis`):** subclase de `RuleBasedStateMachine` con métodos `@rule(...)` para acciones (p. ej. `deposit`, `withdraw`) y `@invariant()` para reglas globales (p. ej. `assert self.account.balance >= 0`).
