# Checklist de revisión humana del oráculo (PBT)

En un flujo anti-slop, el humano no necesita leer cada caso de prueba generado: necesita confirmar que el **oráculo** (la propiedad) y los **generadores** realmente validan el contrato de negocio.

## 1. Calidad del oráculo

- [ ] **Independencia:** la propiedad NO reimplementa el algoritmo de producción con otro nombre.
- [ ] **Fuerza de la aserción:** afirma postcondiciones concretas de negocio, no solo "no lanza error" o "devuelve un objeto".
- [ ] **Falsabilidad:** si introduces mentalmente un bug obvio (cambiar `>` por `>=`, invertir signo, olvidar un ítem), ¿esta propiedad fallaría?
- [ ] **Cobertura de errores:** si la operación puede rechazar entradas inválidas, ¿la propiedad verifica el tipo de error y que el estado previo no se corrompió?

## 2. Calidad de los generadores

- [ ] **Dominio realista completo:** incluye ceros, vacíos, límites máximos, precisión decimal, caracteres especiales y duplicados cuando el contrato los permite.
- [ ] **Sin sobre-filtrado:** `fc.pre()` o `assume()` se usa solo de forma marginal; los valores inválidos se evitan por construcción.
- [ ] **Sin fugas de estado compartido:** cada iteración arranca desde estado limpio (o usa pruebas *stateful* explícitas).

## 3. Reproducibilidad y regresión

- [ ] **Contraejemplos fijados:** todo fallo encontrado por *shrinking* quedó guardado como `examples` (fast-check), `@example` (Hypothesis) o archivo en `proptest-regressions/` (Rust).
- [ ] **Ejecución determinista en fallo:** la configuración permite reproducir fallos de CI (`seed`/`path`, `@reproduce_failure` o archivo de regresión).
- [ ] **Presupuesto de tiempo:** las propiedades rápidas corren en la suite normal (capa 3) y las exploraciones intensivas (p. ej. `numRuns: 2000`) están separadas o configuradas por perfil.
