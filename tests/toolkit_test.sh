#!/usr/bin/env bash
# Tests para scripts/toolkit.py (catálogo determinista entre días/zonas).
# Ejecución: bash tests/toolkit_test.sh (sin red; requiere python3 y git).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

passed=0
failed=0

check() {
  local desc="$1"; shift
  if "$@"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $desc"
  fi
}

freshness_ok() {
  python3 - <<'PY'
import datetime as dt
import sys
sys.path.insert(0, "scripts")
import toolkit
d = dt.date(2026, 12, 2)
assert toolkit.freshness("2027-01-02", d, relative=False) == "✅ vigente"
assert toolkit.freshness("2026-12-20", d, relative=False) == "⚠️ por vencer"
assert toolkit.freshness("2026-11-20", d, relative=False) == "⛔ vencido"
assert toolkit.freshness("2026-12-20", d, relative=True) == "⚠️ vence en 18 d"
assert toolkit.freshness("2026-11-22", d, relative=True) == "⛔ vencido (10 d)"
PY
}

catalog_ok() {
  local out code
  out="$(python3 scripts/toolkit.py catalog --check 2>&1)"
  code=$?
  [ "$code" -eq 0 ] && printf '%s\n' "$out" | grep -q 'en sincronía'
}

render_stable_ok() {
  python3 - <<'PY'
import datetime as dt
import sys
sys.path.insert(0, "scripts")
import toolkit
items, rep, frontend = toolkit.collect(dt.date(2026, 12, 29))
assert not rep.errors, rep.errors
def norm(text):
    return [l for l in text.splitlines()
            if not l.startswith("> Generado por `python3 scripts/toolkit.py catalog` el ")]
assert norm(toolkit.render_catalog(items, dt.date(2026, 12, 28), frontend)) == \
       norm(toolkit.render_catalog(items, dt.date(2026, 12, 29), frontend))
PY
}

check "freshness relativo y estable" freshness_ok
check "catalog --check con CATALOG.md sincronizado" catalog_ok
check "render_catalog no cambia entre días (sin contar encabezado)" render_stable_ok

echo "toolkit_test: ${passed} passed, ${failed} failed"
[ "$failed" -eq 0 ]
