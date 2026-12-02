#!/usr/bin/env bash
# Tests para los assets de skills/architecture-fitness-functions/.
# Verifica estructura YAML, fixtures emparejados (ruleid: / ok:), sintaxis JS/INI
# y ejecuta `semgrep --test` si semgrep está disponible en PATH.
# Ejecución: bash tests/fitness_rules_test.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASSETS="$ROOT/skills/architecture-fitness-functions/assets"
SEMGREP_DIR="$ASSETS/semgrep"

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

# --- 1. Reglas Semgrep: YAML válido, claves obligatorias, fixture emparejado con ruleid: y ok:
shopt -s nullglob
YAML_FILES=("$SEMGREP_DIR"/*.yaml)
shopt -u nullglob

check "semgrep: existe al menos una regla YAML" test "${#YAML_FILES[@]}" -gt 0

for yaml_file in "${YAML_FILES[@]}"; do
  base="$(basename "$yaml_file" .yaml)"
  # Valida YAML y extrae ids usando python3 + PyYAML
  ids="$(python3 - "$yaml_file" <<'PY'
import sys, yaml
path = sys.argv[1]
data = yaml.safe_load(open(path, encoding="utf-8"))
assert isinstance(data, dict) and isinstance(data.get("rules"), list) and data["rules"], "falta lista rules"
for r in data["rules"]:
    for k in ("id", "languages", "severity", "message"):
        assert k in r and r[k], f"falta clave {k}"
    assert "paths" not in r, "evitar paths: para compatibilidad con semgrep --test"
    print(r["id"])
PY
)"
  rc=$?
  check "semgrep ($base): YAML válido y claves obligatorias" test "$rc" -eq 0

  # Buscar fixture emparejado (mismo basename, distinta extensión)
  fixture=""
  for cand in "$SEMGREP_DIR/$base".*; do
    [[ "$cand" == "$yaml_file" ]] && continue
    fixture="$cand"
    break
  done
  check "semgrep ($base): existe fixture emparejado" test -n "$fixture"

  if [[ -n "$fixture" && -n "$ids" ]]; then
    while IFS= read -r rid; do
      [[ -n "$rid" ]] || continue
      check "semgrep ($base): fixture tiene 'ruleid: $rid'" grep -q "ruleid: $rid" "$fixture"
      check "semgrep ($base): fixture tiene 'ok: $rid'" grep -q "ok: $rid" "$fixture"
    done <<< "$ids"
  fi
done

# --- 2. dependency-cruiser.cjs sintaxis válida con node --check
if command -v node >/dev/null 2>&1; then
  check "dependency-cruiser.cjs: sintaxis JS válida" node --check "$ASSETS/dependency-cruiser.cjs"
else
  echo "SKIP: node no instalado"
fi

# --- 3. importlinter.ini es INI válido con sección [importlinter] y contrato layers
check "importlinter.ini: estructura INI válida" python3 - "$ASSETS/importlinter.ini" <<'PY'
import configparser, sys
cp = configparser.ConfigParser()
cp.read(sys.argv[1], encoding="utf-8")
assert "importlinter" in cp, "falta [importlinter]"
assert cp["importlinter"].get("root_package"), "falta root_package"
contracts = [s for s in cp.sections() if s.startswith("importlinter:contract:")]
assert contracts, "falta contrato de capas"
assert cp[contracts[0]].get("type") == "layers", "tipo debe ser layers"
PY

# --- 4. Ejecución real con semgrep --test si está instalado
if command -v semgrep >/dev/null 2>&1; then
  check "semgrep --test pasa en $SEMGREP_DIR" semgrep --test "$SEMGREP_DIR"
else
  echo "SKIP: semgrep no instalado (solo validación estructural ejecutada)"
fi

echo "fitness_rules_test: $passed passed, $failed failed"
(( failed == 0 ))
