#!/usr/bin/env bash
# Tests para los archivos copiables de skills/reference-patterns/assets/.
# Ejecución: bash tests/reference_patterns_test.sh (sin red ni dependencias externas).
# Los de TypeScript necesitan un Node que ejecute .ts directamente (22.18 o posterior).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$ROOT/skills/reference-patterns"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
skipped=0

check() {
  local desc="$1"; shift
  if "$@" >"$WORK/out" 2>&1; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $desc"
    cat "$WORK/out"
  fi
}

# Cada fila P1..P10 de SKILL.md tiene su ficha, y ninguna ficha sobra.
same_ids() {
  diff <(grep -oE '^\| P[0-9]+ \| .* \| .* \| .* \| .* \| .* \|$' "$SKILL/SKILL.md" | grep -oE '^\| P[0-9]+' | tr -d '| ') \
       <(grep -oE '^## P[0-9]+' "$SKILL/references/patterns.md" | tr -d '# ')
}
ten_ids() { [ "$(grep -cE '^## P[0-9]+\. ' "$SKILL/references/patterns.md")" -eq 10 ]; }
# El código adaptado conserva su atribución.
attribution() {
  local f
  for f in typescript/sequencer-by-key.ts python/run_untrusted.py; do
    grep -q 'Copyright (c)' "$SKILL/assets/$f" && grep -q "$f" "$SKILL/assets/THIRD_PARTY_NOTICES.md" || return 1
  done
}
python_assets() {
  cd "$SKILL/assets/python" && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest test_run_untrusted
}
typescript_assets() { node --test "$SKILL/assets/typescript/patterns.test.ts"; }

check "SKILL.md y patterns.md tienen los mismos patrones" same_ids
check "hay diez fichas" ten_ids
check "el código de terceros conserva su atribución" attribution
check "pruebas de Python" python_assets

echo 'const n: number = 1; if (n !== 1) process.exit(1);' >"$WORK/probe.ts"
if command -v node >/dev/null 2>&1 && node "$WORK/probe.ts" >/dev/null 2>&1; then
  check "pruebas de TypeScript" typescript_assets
elif [ -n "${CI:-}" ]; then
  failed=$((failed + 1))
  echo "FAIL: CI debe tener Node 22.18 o posterior para probar los archivos de TypeScript"
else
  skipped=1
  echo "OMITIDO: pruebas de TypeScript (requieren Node 22.18 o posterior)"
fi

echo "reference_patterns: $passed ok, $failed fallos, $skipped omitidos"
[ "$failed" -eq 0 ]
