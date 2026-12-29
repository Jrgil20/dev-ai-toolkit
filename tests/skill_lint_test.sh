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
assert [r["rule"] for r in skills["with-mcp"]["results"]] == ["R1", "R2", "R3", "R4", "R5"]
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

# --- 12. R5: comandos con SKILL_DIR. `lint_body` monta un skill con ese cuerpo (stdin).
shopt -s lastpipe   # `… | lint_body` corre en este shell y conserva OUT y CODE
R5="$WORK/r5"
SK="$R5/skills/demo"
lint_body() {  # lint_body [archivo relativo, por defecto SKILL.md]
  rm -rf "$SK"; mkdir -p "$SK/scripts" "$SK/references/sub"
  : > "$SK/scripts/x.sh"; : > "$SK/scripts/sin-extension"
  printf -- '---\nname: demo\ndescription: Usar cuando haga falta.\n---\n' > "$SK/SKILL.md"
  cat >> "$SK/${1:-SKILL.md}"
  run_lint --root "$R5"
}
r5_ok() { check "R5 válido: $1" test "$CODE" -eq 0; check "R5 válido: $1 (PASS)" contains "$OUT" "[PASS] R5"; }
r5_bad() {  # r5_bad <descripción> <texto esperado>
  check "R5 inválido: $1: sale 1" test "$CODE" -eq 1
  check "R5 inválido: $1: '$2'" contains "$OUT" "$2"
}
DEF='SKILL_DIR="/ruta/a/demo"  # carpeta que contiene este SKILL.md'
block() { printf '```%s\n' "$1"; shift; printf '%s\n' "$@"; printf '```\n'; }

block bash "$DEF" 'bash "$SKILL_DIR/scripts/x.sh" --base main' | lint_body
r5_ok "forma canónica"
check "R5: el título aparece en la salida" contains "$OUT" "R5 SKILL_DIR"

# 12a. Comilla sin cerrar tras la ruta (las formas de los 6 skills afectados).
block bash "$DEF" 'bash "$SKILL_DIR/scripts/x.sh --base origin/main' | lint_body
r5_bad "comilla sin cerrar" 'SKILL.md:7: la comilla de "$SKILL_DIR/scripts/x.sh no se cierra'
block bash "$DEF" 'bash "${SKILL_DIR}/scripts/x.sh --strict' | lint_body
r5_bad "comilla sin cerrar con llaves" 'SKILL.md:7: la comilla de "${SKILL_DIR}/scripts/x.sh no se cierra'
block bash "$DEF" 'bash "$SKILL_DIR/scripts/x.sh --include '"'a|b'"' --run"' | lint_body
r5_bad "comilla cerrada después de los argumentos" "no se cierra"
block bash "$DEF" 'bash "$SKILL_DIR/scripts/x.sh \' '  --skill demo' | lint_body
r5_bad "comilla sin cerrar con continuación" "SKILL.md:7: la comilla"
block bash "$DEF" 'bash "$SKILL_DIR/scripts/x.sh' | lint_body
r5_bad "comilla sin cerrar al final de línea" "SKILL.md:7: la comilla"
printf 'Ejecuta `bash "$SKILL_DIR/scripts/x.sh --help` y corrige.\n' | lint_body
r5_bad "comilla sin cerrar en código en línea" "SKILL.md:5: la comilla"
printf 'El valor `"a` y `bash "$SKILL_DIR/scripts/x.sh verify`.\n' | lint_body
r5_bad "cada tramo en línea se evalúa por separado" "SKILL.md:5: la comilla"
printf '   ```bash\r\n   %s\r\n   bash "$SKILL_DIR/scripts/x.sh a\r\n   ```\r\n' "$DEF" | lint_body
r5_bad "CRLF y bloque sangrado" "SKILL.md:7: la comilla"
block text 'bash "$SKILL_DIR/scripts/x.sh a' | lint_body references/sub/guia.md
r5_bad "references/ anidado" "references/sub/guia.md:2: la comilla"
printf 'Ejecuta `bash "$SKILL_DIR/scripts/x.sh" --help`; `SKILL_DIR` es la carpeta. Texto con $SKILL_DIR/scripts.\n' | lint_body
r5_ok "código en línea bien cerrado y prosa"
block bash "$DEF" 'PATH="$SKILL_DIR/scripts:$PATH"' 'bash "$SKILL_DIR"/scripts/x.sh a' \
  'bash "${SKILL_DIR}/scripts/x.sh"' '[ -d "$SKILL_DIR" ] && echo "usa $SKILL_DIR/scripts/x.sh ahora"' \
  'bash -c "bash \"$SKILL_DIR/scripts/x.sh\" a"' 'echo "$SKILL_DIR no existe"' | lint_body
r5_ok "otras formas correctas de entrecomillar"

# 12b. El script citado tiene que existir dentro del skill.
block bash "$DEF" 'bash "$SKILL_DIR/scripts/no.sh" a' | lint_body
r5_bad "script inexistente" "SKILL.md:7: scripts/no.sh no existe en el skill"
printf 'Usa `$SKILL_DIR/scripts/no.py`.\n' | lint_body references/a.md
r5_bad "script inexistente sin comillas, en references/" "references/a.md:1: scripts/no.py no existe"
block bash "$DEF" 'bash "$SKILL_DIR"/scripts/no.sh' | lint_body
r5_bad "script inexistente con la comilla antes de la barra" "scripts/no.sh no existe"
block bash "$DEF" '"$SKILL_DIR/scripts/otro" a' | lint_body
r5_bad "script inexistente sin extensión" "scripts/otro no existe"
mkdir -p "$R5/skills"; : > "$R5/skills/fuera.sh"
block bash "$DEF" 'bash "$SKILL_DIR/../fuera.sh"' | lint_body
r5_bad "script fuera del skill" "../fuera.sh no existe en el skill"
rm -f "$R5/skills/fuera.sh"
block bash "$DEF" '"$SKILL_DIR/scripts/sin-extension" a' 'ls "$SKILL_DIR/scripts/"' \
  'bash "$SKILL_DIR/scripts/<nombre>.sh"' 'ls "$SKILL_DIR"/scripts/*.sh' 'bash "$SKILL_DIR/scripts/$x.sh"' \
  'cat "$SKILL_DIR/assets/salida.csv"' 'echo \$SKILL_DIR/scripts/no.sh "$SKILL_DIR_OTRO/scripts/no.sh"' | lint_body
r5_ok "carpetas, plantillas, globs, datos y otras variables"

# 12c. Cada bloque bash define SKILL_DIR antes de usarlo.
USE='bash "$SKILL_DIR/scripts/x.sh"'
UNDEF="el bloque usa SKILL_DIR sin definirlo antes"
for lang in bash sh shell console '' 'bash title="x"'; do
  block "$lang" "$USE" | lint_body
  r5_bad "sin definir (cerca '$lang')" "SKILL.md:6: $UNDEF"
done
{ block bash "$DEF" "$USE"; block bash "$USE"; } | lint_body
r5_bad "la definición de otro bloque no cuenta" "SKILL.md:10: $UNDEF"
block bash "$USE" "$DEF" | lint_body
r5_bad "definida después de usarla" "SKILL.md:6: $UNDEF"
block bash "# $DEF" "$USE" | lint_body
r5_bad "definición comentada" "SKILL.md:7: $UNDEF"
block bash 'SKILL_DIR=""' "$USE" | lint_body
r5_bad "definición vacía" "SKILL.md:7: $UNDEF"
block bash 'SKILL_DIR=' "$USE" | lint_body
r5_bad "definición sin valor" "SKILL.md:7: $UNDEF"
block bash "SKILL_DIR=/ruta $USE" | lint_body
r5_bad "asignación como prefijo del comando" "SKILL.md:6: $UNDEF"
block bash 'SKILL_DIR=/ruta \' "  $USE" | lint_body
r5_bad "asignación como prefijo con continuación" "SKILL.md:7: $UNDEF"
block bash 'MY_SKILL_DIR=/ruta' "$USE" | lint_body
r5_bad "otra variable con nombre parecido" "SKILL.md:7: $UNDEF"
printf '````markdown\n```bash\n%s\n```\n````\n```bash\n%s\n```\n' "$DEF" "$USE" | lint_body
r5_bad "una cerca anidada no invierte el estado" "SKILL.md:11: $UNDEF"
for def in 'export SKILL_DIR=/ruta' 'SKILL_DIR="$(cd "$(dirname "$0")" && pwd)"' 'A=1 SKILL_DIR=/ruta' \
           'cd /tmp && SKILL_DIR=/ruta; ls' 'for SKILL_DIR in a b; do :; done' 'read -r SKILL_DIR' \
           ': "${SKILL_DIR:=/ruta}"' '# usa $SKILL_DIR/scripts/x.sh
SKILL_DIR=/ruta' '$ SKILL_DIR=/ruta'; do
  block bash "$def" "$USE" | lint_body
  r5_ok "definición '$def'"
done
block bash "SKILL_DIR=/ruta; $USE" | lint_body
r5_ok "definición y uso en la misma línea"
block bash 'bash "${SKILL_DIR:-/ruta}/scripts/x.sh"' | lint_body
r5_ok "valor por defecto"
block python 'print("$SKILL_DIR/scripts/x.sh")' | lint_body
r5_ok "un bloque que no es bash no exige definición"

# 12d. Una referencia ilegible no pasa por revisada.
printf '\377\n' | lint_body references/a.md
r5_bad "references/ no UTF-8" "references/a.md: no se pudo leer"

# --- 13. Sin skills que revisar no hay éxito.
mkdir -p "$WORK/vacio/skills"
for opts in "" --strict --json; do
  # shellcheck disable=SC2086
  run_lint --root "$WORK/vacio" $opts
  check "raíz vacía $opts: sale 2" test "$CODE" -eq 2
  check "raíz vacía $opts: lo explica" contains "$ERR" "ningún skill que revisar"
done

# --- 14. Encabezados dentro de una cerca no cuentan, aunque contenga cercas más cortas.
mkdir -p "$WORK/cercas/skills/demo"
printf -- '---\nname: demo\ndescription: Usar cuando haga falta.\n---\n````md\n```\n## Errores\nNo usar.\n```\n````\n' \
  > "$WORK/cercas/skills/demo/SKILL.md"
run_lint --root "$WORK/cercas"
check "encabezado en cerca anidada: R2 avisa" contains "$OUT" "[WARN] R2"
check "límite en cerca anidada: R3 avisa" contains "$OUT" "[WARN] R3"

echo "skill_lint_test: $passed passed, $failed failed"
(( failed == 0 ))
