# Checklist de violaciones de dependencias

Referencia de auditoría. Cargar solo durante revisiones de arquitectura.

## Cómo detectar mecánicamente

Este bloque es una **heurística** de primer filtro, no un oráculo. Para reglas bloqueantes en CI usa el skill `architecture-fitness-functions` (dependency-cruiser, import-linter, ArchUnit, Semgrep).

Busca imports prohibidos en Python y en TypeScript/JavaScript. Ajusta las dos últimas líneas a las carpetas del proyecto y ejecuta el bloque entero con `bash`:

```bash
export LC_ALL=C
w='[A-Za-z0-9_]'; fin='([^A-Za-z0-9_]|$)'; q="[\"'\`]"
ini="^([^#\"']*[;:])?[[:space:]]*"                             # inicio de sentencia Python, nunca un comentario
lista="($w[A-Za-z0-9_.]*([[:space:]]+as[[:space:]]+$w+)?[[:space:]]*,[[:space:]]*)*"  # `import os, sys, ...`
js="^(([^/]|/[^/*])*[^A-Za-z0-9_\$./])?(from|import|require)[[:space:]]*\(?[[:space:]]*$q"  # texto previo sin // ni /*
py_fw='sqlalchemy|fastapi|requests|boto3|prisma|django|flask'
js_fw='@prisma/client|typeorm|sequelize|mongoose|express|fastify|@nestjs/[a-z-]+|axios'
fallo=0

# buscar CARPETA EXTENSIONES PATRÓN [EXCEPCIÓN]: imprime cada import prohibido.
buscar() {
  local rc=0 e inc=() hits
  for e in $2; do inc+=("--include=*.$e"); done
  hits="$(grep -raHnE "${inc[@]}" -e "$3" "$1")" || rc=$?
  if [ "$rc" -gt 1 ]; then echo "ERROR: grep no pudo revisar $1 (código $rc)"; fallo=2; return; fi
  if [ -n "${4:-}" ] && [ -n "$hits" ]; then hits="$(printf '%s\n' "$hits" | grep -avE -e "$4")"; fi
  if [ -n "$hits" ]; then printf '%s\n' "$hits"; [ "$fallo" -eq 2 ] || fallo=1; fi
}

# revisar CARPETA CAPAS_PROHIBIDAS CAPAS_PERMITIDAS (`app.domain.infra` pertenece a domain: no es una violación)
revisar() {
  local py='py pyi' ts='ts tsx mts cts js jsx mjs cjs vue svelte' n
  n="$(find "$1" -type f \( -name '*.py' -o -name '*.pyi' -o -name '*.[jt]s' -o -name '*.[jt]sx' -o -name '*.[cm][jt]s' -o -name '*.vue' -o -name '*.svelte' \) 2>/dev/null | wc -l)"
  if [ "$n" -eq 0 ]; then echo "ERROR: $1 no existe o no tiene archivos Python ni TS/JS"; fallo=2; return; fi
  buscar "$1" "$py" "$ini(from[[:space:]]+|import[[:space:]]+$lista)\.*($w+\.)*($2)$fin" \
    ":[0-9]+:[[:space:]]*(from[[:space:]]+\.*($w+\.)*($3)\.($w+\.)*($2)$fin|import[[:space:]]+($w+\.)*($3)\.($w+\.)*($2)[^,;]*\$)"
  buscar "$1" "$py" "${ini}from[[:space:]]+\.*($w+\.)*$w*[[:space:]]+import[[:space:]]*\(?[[:space:]]*$lista($2)$fin" \
    ":[0-9]+:[[:space:]]*from[[:space:]]+\.*($w+\.)*($3)(\.$w+)*[[:space:]]+import"
  buscar "$1" "$py" "$ini(from|import)[[:space:]]+$lista($py_fw)$fin"
  buscar "$1" "$ts" "$js([^\"'\`]*/)?($2)([/.]|$q)" ":[0-9]+:([[:space:]]*\*|.*$q([^\"'\`]*/)?($3)/([^\"'\`]*/)?($2)([/.]|$q))"
  buscar "$1" "$ts" "$js(($js_fw)(/|$q)|(\.\./)*\.\.(/index[^/]*|/)?$q)" ":[0-9]+:[[:space:]]*\*"
  echo "$1: $n archivos revisados"
}

revisar src/domain 'application|adapters|infrastructure|infra|presentation|ui' 'domain'
revisar src/application 'adapters|infrastructure|infra|presentation|ui' 'application|domain'
case "$fallo" in 0) echo "LIMPIO" ;; 1) echo "HAY VIOLACIONES" ;; *) echo "REVISIÓN INCOMPLETA" ;; esac
(exit "$fallo")
```

Solo `LIMPIO` (código 0) significa que no se encontraron imports prohibidos. `HAY VIOLACIONES` sale con 1. `REVISIÓN INCOMPLETA` sale con 2: una carpeta no existe, no tiene archivos o `grep` falló; nunca lo reportes como limpio.

Límites conocidos, a revisar a mano:
- No resuelve alias propios, reexportaciones, `importlib`, dependencias transitivas ni un `from x import (` repartido en varias líneas.
- `from '..'` se marca siempre: desde la raíz de la capa sale de ella, pero en una subcarpeta puede ser su propio índice.
- Una subcarpeta propia llamada como otra capa (`./ui/` dentro de `domain/`) y el código citado en un docstring o en un comentario de varias líneas también se marcan.

Sin shell (solo Grep), busca en cada capa los imports cuyo primer segmento de capa sea uno prohibido: en Python `^\s*(from|import)\s+\.*(\w+\.)*(infrastructure|infra|adapters|…)\b` y `^\s*from\s+\S+\s+import\s+.*\b(infrastructure|…)\b`; en TS/JS `(from|import|require)\s*\(?\s*["']([^"']*/)?(infrastructure|…)(/|["'])`. Descarta los que pasan antes por la propia capa, como `app.domain.infra`.

## Catálogo de violaciones frecuentes

### V1 — Framework en el dominio
**Síntoma**: entidad con decoradores de ORM (`@Entity`, `Base` de SQLAlchemy, modelos de Django) o tipos de framework en firmas.
**Corrección**: entidad pura en Domain; modelo de persistencia separado en Infrastructure + mapper en el repositorio.

### V2 — Caso de uso instanciando adaptadores
**Síntoma**: `PostgresRepo()` o `TwilioClient()` dentro del caso de uso.
**Corrección**: el caso de uso recibe el puerto por constructor; la instanciación vive solo en el composition root (Infrastructure).

### V3 — DTO/entidad del dominio expuesto en la API
**Síntoma**: el controlador serializa la entidad directamente como respuesta HTTP.
**Corrección**: presenter/mapper en Interface Adapters que produce un DTO de respuesta. Cambios de API dejan de forzar cambios de dominio.

### V4 — Lógica de negocio en el controlador
**Síntoma**: `if` de reglas de negocio, cálculos o validaciones de invariantes en el handler HTTP/bot.
**Corrección**: mover a caso de uso (orquestación) o a la entidad/VO (invariantes).

### V5 — Puerto definido en Infrastructure
**Síntoma**: la interfaz vive junto a su implementación; Application importa desde `infrastructure/`.
**Corrección**: el puerto se declara en la capa que lo consume (Domain o Application); Infrastructure solo lo implementa.

### V6 — Dependencia oculta del reloj/random/env
**Síntoma**: `datetime.now()`, `random()`, `os.environ` dentro de Domain o Application.
**Corrección**: puertos `Clock`, `RandomSource`, config inyectada. Hace la lógica testeable de forma determinista.

### V7 — Transacción manejada en el dominio
**Síntoma**: `session.commit()` o manejo de transacciones dentro de entidades o servicios de dominio.
**Corrección**: la unidad de trabajo se controla en Application (o en un decorador de caso de uso en Infrastructure).

## Formato de reporte de auditoría

```markdown
# Auditoría de arquitectura: [proyecto]
## Resumen
| Capa | Archivos | Violaciones |
## Violaciones
| # | Regla | Ubicación | Evidencia (import/línea) | Corrección |
## Deuda aceptable
(violaciones conscientes con justificación, si las hay)
```
