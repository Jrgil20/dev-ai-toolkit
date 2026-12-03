#!/usr/bin/env bash
# Tests para scripts/skill_lint.py.
# Ejecución: bash tests/skill_lint_test.sh (sin red; requiere python3).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/skill_lint.py"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_lint() {
  OUT="$(python3 "$SCRIPT" "$@" 2>"$WORK/stderr")"
  CODE=$?
  ERR="$(cat "$WORK/stderr")"
}

check() {
  local desc="$1"; shift
  if "$@"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $desc"
  fi
}
contains() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }

# --- Árbol de fixtures: 5 skills propios + 1 standalone; vendor/ y external/ se ignoran.
TREE="$WORK/tree"
mkdir -p "$TREE/skills/good-skill" \
         "$TREE/skills/bad-desc" \
         "$TREE/skills/bad-recovery" \
         "$TREE/skills/bad-scope" \
         "$TREE/skills/with-mcp" \
         "$TREE/standalone/standalone-skill" \
         "$TREE/vendor/bad-vendor" \
         "$TREE/external/bad-external"

cat > "$TREE/skills/good-skill/SKILL.md" <<'EOF'
---
name: good-skill
description: Revisa un diff y reporta hallazgos. Usar cuando el usuario pide revisar código.
metadata:
  status: "active"
---

# Good Skill

## Cuándo no usar

- Fuera de alcance: cambios de infraestructura.

## Recuperación de errores

Si algo falla, lee la salida, corrige la causa y repite el paso.
EOF

cat > "$TREE/skills/bad-desc/SKILL.md" <<'EOF'
---
name: bad-desc
description: Revisa un diff y reporta hallazgos con formato fijo.
---

# Bad Desc

## Cuándo no usar

- Fuera de alcance: cambios de infraestructura.

## Recuperación de errores

Si algo falla, lee la salida y corrige la causa.
EOF

cat > "$TREE/skills/bad-recovery/SKILL.md" <<'EOF'
---
name: bad-recovery
description: Revisa un diff. Usar cuando el usuario pide revisar código.
---

# Solo límites

## Cuándo no usar

- Cambios de infraestructura.
EOF

cat > "$TREE/skills/bad-scope/SKILL.md" <<'EOF'
---
name: bad-scope
description: Revisa un diff. Usar cuando el usuario pide revisar código.
---

# Bad Scope

## Recuperación de errores

Si algo falla, revisa la salida y corrige la causa antes de repetir.
EOF

cat > "$TREE/skills/with-mcp/SKILL.md" <<'EOF'
---
name: with-mcp
description: Revisa un diff. Usar cuando el usuario pide revisar código.
---

# With MCP

## Cuándo no usar

- Fuera de alcance: cambios de infraestructura.

## Recuperación de errores

Si algo falla, lee la salida y corrige la causa.
EOF
printf '{"mcpServers": {}}\n' > "$TREE/skills/with-mcp/.mcp.json"

cat > "$TREE/standalone/standalone-skill/SKILL.md" <<'EOF'
---
name: standalone-skill
description: Revisa documentación. Usar cuando el usuario pide revisar docs.
---

# Standalone Skill

## Cuándo no usar

- Fuera de alcance: código de producción.

## Recuperación de errores

Si algo falla, lee la salida y corrige la causa.
EOF

cat > "$TREE/vendor/bad-vendor/SKILL.md" <<'EOF'
---
name: bad-vendor
description: Sin disparadores ni límites declarados.
---

# Bad Vendor
EOF
printf '{"mcpServers": {}}\n' > "$TREE/vendor/bad-vendor/.mcp.json"

cat > "$TREE/external/bad-external/SKILL.md" <<'EOF'
---
name: bad-external
description: Sin disparadores ni límites declarados.
---

# Bad External
EOF
printf '{"mcpServers": {}}\n' > "$TREE/external/bad-external/.mcp.json"

# --- 1. Skill que cumple todo: PASS, exit 0, --root y --skill funcionan.
run_lint --root "$TREE" --skill good-skill
check "--skill PASS: sale 0" test "$CODE" -eq 0
check "--skill PASS: imprime [PASS] R1" contains "$OUT" "[PASS] R1"
check "--skill PASS: imprime [PASS] R2" contains "$OUT" "[PASS] R2"
check "--skill PASS: imprime [PASS] R3" contains "$OUT" "[PASS] R3"
check "--skill PASS: imprime [PASS] R4" contains "$OUT" "[PASS] R4"
check "--skill PASS: no imprime [WARN]" lacks "$OUT" "[WARN]"
check "--skill PASS: cuenta 1 skill" contains "$OUT" "skills=1"
check "--skill filtra los demás skills" lacks "$OUT" "bad-desc"

# --- 2. R1: description sin frases de activación -> WARN.
run_lint --root "$TREE" --skill bad-desc
check "R1: sale 0 sin --strict" test "$CODE" -eq 0
check "R1: emite [WARN] R1" contains "$OUT" "[WARN] R1"
check "R1: explica activación" contains "$OUT" "activación"

# --- 3. R2: cuerpo sin heading de recuperación -> WARN.
run_lint --root "$TREE" --skill bad-recovery
check "R2: sale 0 sin --strict" test "$CODE" -eq 0
check "R2: emite [WARN] R2" contains "$OUT" "[WARN] R2"
check "R2: nombra la recuperación" contains "$OUT" "recuperación de errores"

# --- 4. R3: cuerpo sin límites -> WARN.
run_lint --root "$TREE" --skill bad-scope
check "R3: sale 0 sin --strict" test "$CODE" -eq 0
check "R3: emite [WARN] R3" contains "$OUT" "[WARN] R3"
check "R3: explica los límites" contains "$OUT" "cuándo no usar"

# --- 5. --strict: WARN pasa a exit 1; un PASS sigue en 0.
run_lint --root "$TREE" --skill bad-desc --strict
check "--strict con WARN: sale 1" test "$CODE" -eq 1
run_lint --root "$TREE" --skill good-skill --strict
check "--strict con PASS: sale 0" test "$CODE" -eq 0

# --- 6. R4: .mcp.json embebido -> ERROR, exit 1 incluso sin --strict.
run_lint --root "$TREE" --skill with-mcp
check "R4: sale 1 sin --strict" test "$CODE" -eq 1
check "R4: emite [ERROR] R4" contains "$OUT" "[ERROR] R4"
check "R4: nombra .mcp.json" contains "$OUT" ".mcp.json"

# --- 7. Árbol completo: vendor/ y external/ nunca se escanean.
run_lint --root "$TREE"
check "árbol completo: sale 1 por el ERROR de R4" test "$CODE" -eq 1
check "árbol completo: ignora vendor/" lacks "$OUT" "bad-vendor"
check "árbol completo: ignora external/" lacks "$OUT" "bad-external"
check "árbol completo: cuenta 6 skills" contains "$OUT" "skills=6"
check "árbol completo: resumen ERROR=1" contains "$OUT" "ERROR=1"
check "árbol completo: resumen WARN=3" contains "$OUT" "WARN=3"
check "árbol completo: resumen PASS=2" contains "$OUT" "PASS=2"

# --- 8. --json: objeto estable con reglas, estados y conteos.
run_lint --root "$TREE" --json
check "--json: sale 1 por el ERROR" test "$CODE" -eq 1
JSON_CHECK="$(printf '%s' "$OUT" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert set(d) == {"root", "strict", "skills", "summary", "ok"}, sorted(d)
assert d["strict"] is False and d["ok"] is False
assert d["summary"] == {"skills": 6, "errors": 1, "warnings": 3, "passed": 2}, d["summary"]
skills = {s["name"]: s for s in d["skills"]}
assert [r["rule"] for r in skills["with-mcp"]["results"]] == ["R1", "R2", "R3", "R4"]
assert skills["with-mcp"]["status"] == "error"
assert skills["good-skill"]["status"] == "pass"
warns = [r for r in skills["bad-desc"]["results"] if r["status"] == "warn"]
assert warns and warns[0]["rule"] == "R1"
print("ok")
')"
check "--json: esquema y conteos estables" test "$JSON_CHECK" = "ok"

run_lint --root "$TREE" --skill good-skill --json
check "--json con PASS: ok true" contains "$OUT" '"ok": true'
check "--json con PASS: sale 0" test "$CODE" -eq 0

# --- 9. -h documenta la interfaz y sale 0.
run_lint -h
check "-h: sale 0" test "$CODE" -eq 0
check "-h: documenta --root" contains "$OUT" "--root"
check "-h: documenta --skill" contains "$OUT" "--skill"
check "-h: documenta --strict" contains "$OUT" "--strict"
check "-h: documenta --json" contains "$OUT" "--json"

# --- 10. Uso inválido -> exit 2.
run_lint --root "$WORK/no-existe"
check "root inexistente: sale 2" test "$CODE" -eq 2
check "root inexistente: explica en stderr" contains "$ERR" "no existe"
run_lint --root "$TREE" --skill no-existe
check "--skill inexistente: sale 2" test "$CODE" -eq 2
run_lint --flag-invalida
check "opción inválida: sale 2" test "$CODE" -eq 2

# --- 11. Repo real: sin ERROR (los WARN no bloquean sin --strict).
run_lint
check "repo real: sale 0" test "$CODE" -eq 0
check "repo real: ningún [ERROR]" lacks "$OUT" "[ERROR]"
check "repo real: escanea skills propios" contains "$OUT" "skills/code-review/SKILL.md"

echo "skill_lint_test: $passed passed, $failed failed"
(( failed == 0 ))
