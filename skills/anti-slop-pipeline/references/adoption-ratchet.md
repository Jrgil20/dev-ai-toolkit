# Plan de adopción progresiva (Efecto Trinquete / Ratchet)

Montar las 4 capas completas desde el día 1 en un proyecto existente suele derivar en sobre-ingeniería y fricción. Aplica el **efecto trinquete**: empieza pequeño, demuestra el valor con datos y bloquea regresiones para que el rigor solo pueda subir.

## Semana 1: demostración rápida sin frenar el ritmo

1. **Elige un único módulo crítico** del backend donde un agente ya haya escrito código y tests (pagos, cálculo de impuestos, permisos, estado de órdenes).
2. **Corre una prueba de fuego de rigor:**
   - Ejecuta `mutation-testing/scripts/mutation-scope.sh` (p. ej. Stryker) sobre ese módulo, **o**
   - Escribe **una sola prueba Property-Based** (`property-based-testing`) sobre una invariante clave del módulo.
   - Si el *mutation score* queda muy por debajo de la cobertura o la propiedad encuentra un contraejemplo, ya tienes evidencia objetiva de dónde está la fuga de rigor.
3. **Agrega 3 reglas deterministas para los 3 errores más repetidos.**
   - Identifica los 3 fallos que más ves repetir a tus agentes (p. ej. `catch` vacíos, `req.body as DTO`, imports entre capas prohibidas).
   - Codifícalos con `architecture-fitness-functions` (Semgrep / `dependency-cruiser` / `import-linter`).
   - Conéctalos en `verify-pipeline.conf` (Capa 1) y en un git hook `pre-commit` obligatorio para que el agente se autocorrija en el mismo ciclo antes de avisarte.

## Reglas del efecto trinquete (*Ratchet*)

1. **Los umbrales solo suben.** Si hoy tu módulo crítico tiene 62 % de *mutation score*, fija el bloqueo en 60 % y súbelo cada sprint (65 % → 72 % → >80 %). Nunca bajes un umbral para hacer pasar un PR.
2. **Bug humano → regla automática.** Cada bug o desviación que un humano encuentre en revisión se registra en `verification-metrics` (`escape-ledger.csv`) y genera una regla determinista o propiedad PBT con fixture reproducible.
3. **Expansión por capas.**
   - Semana 1–2: Capa 1 (estática + 3 fitness functions) + 1 módulo en Capa 3.
   - Semana 3–4: Capa 2 (revisión de *callers* fuera del diff) + `.oracle-lock` en contratos críticos.
   - Mes 2+: Capa 4 (Testcontainers en repositorios críticos + `oasdiff` en CI) y reporte mensual de las 4 métricas.
