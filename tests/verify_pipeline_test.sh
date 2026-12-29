#!/usr/bin/env bash
# Tests para skills/anti-slop-pipeline/scripts/verify-pipeline.sh.
# Ejecución: bash tests/verify_pipeline_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/anti-slop-pipeline/scripts/verify-pipeline.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_pipe() {
  OUT="$(bash "$SCRIPT" "$@" 2>"$WORK/stderr")"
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

# --- 1. Todos pasan -> sale 0 y RESULTADO: OK
cat > "$WORK/ok.conf" <<'EOF'
# comentario
1 | lint | echo ok-lint
2 | review | echo ok-review
3 | tests | echo ok-tests
4 | integ | echo ok-integ
EOF

run_pipe --config "$WORK/ok.conf"
check "todo OK: sale 0" test "$CODE" -eq 0
check "todo OK: imprime PASS L1" contains "$OUT" "[PASS] L1 lint"
check "todo OK: imprime PASS L4" contains "$OUT" "[PASS] L4 integ"
check "todo OK: imprime RESULTADO: OK" contains "$OUT" "RESULTADO: OK"

# --- 2. Falla en L1 corre todos los checks de L1 pero salta L3 con [SKIP]
cat > "$WORK/fail_l1.conf" <<'EOF'
1 | check-a | echo fallo-a && exit 1
1 | check-b | echo ok-b
3 | slow-test | echo no-deberia-correr
EOF

run_pipe --config "$WORK/fail_l1.conf" --log "$WORK/history.tsv"
check "falla L1: sale 1" test "$CODE" -eq 1
check "falla L1: reporta FAIL en check-a" contains "$OUT" "[FAIL] L1 check-a"
check "falla L1: ejecuta check-b de la misma capa" contains "$OUT" "[PASS] L1 check-b"
check "falla L1: marca L3 como SKIP" contains "$OUT" "[SKIP] L3 slow-test"
check "falla L1: imprime tail del fallo" contains "$OUT" "fallo-a"
check "falla L1: imprime RESULTADO: FALLA en capa 1 (1 de 2 checks fallaron)" contains "$OUT" "RESULTADO: FALLA en capa 1 (1 de 2 checks fallaron)"

# Verificar TSV generado por --log
LOG_CONTENT="$(cat "$WORK/history.tsv")"
check "--log: escribe 3 filas TSV" test "$(wc -l < "$WORK/history.tsv" | tr -d ' ')" -eq 3
check "--log: registra FAIL para check-a" contains "$LOG_CONTENT" $'\tL1\tcheck-a\tFAIL\t'
check "--log: registra PASS para check-b" contains "$LOG_CONTENT" $'\tL1\tcheck-b\tPASS\t'
check "--log: registra SKIP para slow-test" contains "$LOG_CONTENT" $'\tL3\tslow-test\tSKIP\t'

# --- 3. --max-layer limita capas
run_pipe --config "$WORK/ok.conf" --max-layer 2
check "--max-layer 2: sale 0" test "$CODE" -eq 0
check "--max-layer 2: ejecuta L2" contains "$OUT" "[PASS] L2 review"
check "--max-layer 2: omite L3" lacks "$OUT" "L3 tests"

# --- 4. --only-layer ejecuta solo esa capa
run_pipe --config "$WORK/ok.conf" --only-layer 3
check "--only-layer 3: sale 0" test "$CODE" -eq 0
check "--only-layer 3: ejecuta L3" contains "$OUT" "[PASS] L3 tests"
check "--only-layer 3: omite L1" lacks "$OUT" "L1 lint"

# --- 5. --timeout 1 corta un sleep 3 y cuenta como FAIL
cat > "$WORK/timeout.conf" <<'EOF'
1 | slow | sleep 3
EOF
if command -v timeout >/dev/null 2>&1; then
  run_pipe --config "$WORK/timeout.conf" --timeout 1
  check "--timeout 1: sale 1" test "$CODE" -eq 1
  check "--timeout 1: marca FAIL con timeout" contains "$OUT" "[FAIL] L1 slow"
  check "--timeout 1: indica timeout 1s" contains "$OUT" "timeout 1s"
else
  echo "SKIP: binario timeout no disponible"
fi

# --- 6. Línea malformada -> sale 2
cat > "$WORK/bad.conf" <<'EOF'
1 | sin-comando
EOF
run_pipe --config "$WORK/bad.conf"
check "línea malformada: sale 2" test "$CODE" -eq 2
check "línea malformada: explica error" contains "$ERR" "malformada"

# --- 7. Capa fuera de rango -> sale 2
cat > "$WORK/bad_layer.conf" <<'EOF'
9 | fuera | echo x
EOF
run_pipe --config "$WORK/bad_layer.conf"
check "capa 9 inválida: sale 2" test "$CODE" -eq 2

# --- 8. Archivo inexistente -> sale 2
run_pipe --config "$WORK/no-existe.conf"
check "config inexistente: sale 2" test "$CODE" -eq 2

# --- 9. Muestreo estocástico auditable (--sample + --seed):
# Capa 1 corre 100% (2/2), Capa 3 muestrea 50% (2 de 4 PASS + 2 OMIT-SAMPLE)
cat > "$WORK/sample.conf" <<'EOF'
1 | l1-a | echo ok
1 | l1-b | echo ok
3 | l3-a | echo ok
3 | l3-b | echo ok
3 | l3-c | echo ok
3 | l3-d | echo ok
EOF

run_pipe --config "$WORK/sample.conf" --sample 50 --seed s1 --log "$WORK/sample.tsv"
OUT_S1="$OUT"
check "sample 50%: sale 0" test "$CODE" -eq 0
check "sample 50%: imprime SEED: s1" contains "$OUT_S1" "SEED: s1"
check "sample 50%: L1 corre l1-a (nunca se muestrea)" contains "$OUT_S1" "[PASS] L1 l1-a"
check "sample 50%: L1 corre l1-b (nunca se muestrea)" contains "$OUT_S1" "[PASS] L1 l1-b"
l3_pass_count="$(printf '%s\n' "$OUT_S1" | grep -c '^\[PASS\] L3 ' || true)"
l3_omit_count="$(printf '%s\n' "$OUT_S1" | grep -c '^\[OMIT-SAMPLE\] L3 ' || true)"
check "sample 50%: L3 ejecuta exactamente 2 de 4 checks" test "$l3_pass_count" -eq 2
check "sample 50%: L3 omite exactamente 2 de 4 checks" test "$l3_omit_count" -eq 2
check "sample --log: registra SAMPLE_SKIP en TSV" contains "$(cat "$WORK/sample.tsv")" $'\tSAMPLE_SKIP\t'

# Reproducibilidad exacta con misma semilla
run_pipe --config "$WORK/sample.conf" --sample 50 --seed s1
OUT_S1_REPLAY="$OUT"
check "sample replay: misma semilla selecciona exactamente los mismos checks" test "$(printf '%s\n' "$OUT_S1" | grep -E '^\[(PASS|OMIT-SAMPLE)\] L3 ' | sed 's/ ([0-9]*s)//')" = "$(printf '%s\n' "$OUT_S1_REPLAY" | grep -E '^\[(PASS|OMIT-SAMPLE)\] L3 ' | sed 's/ ([0-9]*s)//')"

# Auto-seed cuando se omite --seed
run_pipe --config "$WORK/sample.conf" --sample 50
check "sample auto-seed: sale 0" test "$CODE" -eq 0
check "sample auto-seed: genera e imprime SEED" contains "$OUT" "SEED: "

# --sample fuera de rango -> sale 2
run_pipe --config "$WORK/sample.conf" --sample 0
check "--sample 0: sale 2" test "$CODE" -eq 2
run_pipe --config "$WORK/sample.conf" --sample 101
check "--sample 101: sale 2" test "$CODE" -eq 2

# -h no filtra set -euo pipefail
run_pipe -h
check "-h: sale 0" test "$CODE" -eq 0
check "-h: documenta --sample" contains "$OUT" "--sample"
check "-h: no imprime set -euo pipefail" lacks "$OUT" "set -euo pipefail"


# --- Selección vacía no puede dar OK; pipefail debe propagar el fallo
cat > "$WORK/empty-layer.conf" <<'CONF'
1 | lint | echo ok-lint
CONF
run_pipe --config "$WORK/empty-layer.conf" --only-layer 3
check "only-layer sin checks: sale 1" test "$CODE" -eq 1
check "only-layer sin checks: reporta 0 checks" contains "$ERR" "0 checks"
check "only-layer sin checks: no imprime OK" lacks "$OUT" "RESULTADO: OK"
cat > "$WORK/pipefail.conf" <<'CONF'
1 | lint | false | tee /dev/null
CONF
run_pipe --config "$WORK/pipefail.conf"
check "pipefail: false | tee falla" test "$CODE" -eq 1
check "pipefail: se marca FAIL" contains "$OUT" "[FAIL]"

# --- SKILLS_DIR: los comandos encuentran los skills vecinos sin rutas fijas
echo '1 | dir | echo "DIR=$SKILLS_DIR" && false' > "$WORK/dir.conf"
unset SKILLS_DIR
run_pipe --config "$WORK/dir.conf"
check "SKILLS_DIR por defecto: la carpeta de los skills" contains "$OUT" "DIR=$ROOT/skills"
OUT="$(SKILLS_DIR=/otra bash "$SCRIPT" --config "$WORK/dir.conf" 2>&1)"
check "SKILLS_DIR se puede cambiar por entorno" contains "$OUT" "DIR=/otra"
mkdir -p "$WORK/inst"; ln -s "$ROOT/skills/anti-slop-pipeline" "$WORK/inst/anti-slop-pipeline"
OUT="$(bash "$WORK/inst/anti-slop-pipeline/scripts/verify-pipeline.sh" --config "$WORK/dir.conf" 2>&1)"
check "skill instalado como enlace: usa la carpeta del enlace" contains "$OUT" "/inst"

# --- Alternativas de mutación de la plantilla, tal como están escritas, con herramientas falsas
EXAMPLE="$ROOT/skills/anti-slop-pipeline/assets/verify-pipeline.conf.example"
PROJ="$WORK/proj"; mkdir -p "$PROJ/bin"
cat > "$PROJ/bin/mutmut" <<'STUB'
#!/usr/bin/env bash
# Como mutmut: `run` sale con 0 aunque sobrevivan mutantes; sin datos, export-cicd-stats no escribe nada y sale con 0.
[[ "$1" == run ]] && exit "${MM_RUN:-0}"
[[ -n "${MM_KILLED:-}" ]] || exit 0
mkdir -p mutants
echo "{\"killed\":$MM_KILLED,\"survived\":$((100-MM_KILLED)),\"total\":100,\"no_tests\":0,\"skipped\":0,\"timeout\":0,\"check_was_interrupted_by_user\":0}" > mutants/mutmut-cicd-stats.json
STUB
printf '#!/usr/bin/env bash\necho "gradle $*"\n' > "$PROJ/gradlew"; chmod +x "$PROJ/gradlew" "$PROJ/bin/mutmut"
# alternativa NOMBRE: activa solo esa línea de la plantilla y la ejecuta en el proyecto
alternativa() {
  sed -n "s/^# \(3 | $1 |.*\)/\1/p" "$EXAMPLE" > "$WORK/alt.conf"
  [[ -s "$WORK/alt.conf" ]] || { OUT="la plantilla no trae $1"; CODE=99; return; }
  OUT="$(cd "$PROJ" && PATH="$PROJ/bin:$PATH" bash "$SCRIPT" --config "$WORK/alt.conf" 2>&1)"; CODE=$?
}
MM_KILLED=90 alternativa mutation-mutmut; check "mutmut con score suficiente: pasa" test "$CODE" -eq 0
MM_KILLED=50 alternativa mutation-mutmut; check "mutmut con sobrevivientes: falla" test "$CODE" -eq 1
MM_KILLED=90 alternativa mutation-mutmut; alternativa mutation-mutmut
check "mutmut sin datos nuevos no reutiliza el score anterior" test "$CODE" -eq 1
MM_KILLED=90 MM_RUN=1 alternativa mutation-mutmut; check "mutmut run con error: falla" test "$CODE" -eq 1
alternativa mutation-gradle; check "Gradle sin build: falla" test "$CODE" -eq 1
echo 'pitest { targetClasses = ["a"] }' > "$PROJ/build.gradle"
alternativa mutation-gradle; check "Gradle sin mutationThreshold: falla" test "$CODE" -eq 1
printf 'pitest {\n  // mutationThreshold = 80\n  mutationThreshold = 0\n}\n' > "$PROJ/build.gradle"
alternativa mutation-gradle; check "Gradle con mutationThreshold comentado o 0: falla" test "$CODE" -eq 1
printf 'pitest {\n  mutationThreshold = 80\n}\n' > "$PROJ/build.gradle"
alternativa mutation-gradle; check "Gradle con mutationThreshold: pasa" test "$CODE" -eq 0
rm "$PROJ/build.gradle"; printf 'pitest {\n    mutationThreshold.set(80)\n}\n' > "$PROJ/build.gradle.kts"
alternativa mutation-gradle; check "Gradle Kotlin con mutationThreshold.set: pasa" test "$CODE" -eq 0
check "la plantilla activa una sola línea de mutación" test "$(grep -c '^3 | mutation-' "$EXAMPLE")" -eq 1

echo "verify_pipeline_test: $passed passed, $failed failed"
(( failed == 0 ))
