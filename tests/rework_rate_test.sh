#!/usr/bin/env bash
# Tests para skills/verification-metrics/scripts/rework-rate.sh.
# Ejecución: bash tests/rework_rate_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/verification-metrics/scripts/rework-rate.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_in() {
  local dir="$1"; shift
  OUT="$(cd "$dir" && bash "$SCRIPT" "$@" 2>"$WORK/stderr")"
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

REPO="$WORK/repo"
mkdir -p "$REPO/src"
(
  cd "$REPO"
  git init -q -b main

  # Commit 1 (2026-11-01): crea a.ts, b.ts y pnpm-lock.yaml (excluido)
  echo "v1" > src/a.ts
  echo "v1" > src/b.ts
  echo "lock1" > pnpm-lock.yaml
  git add .
  GIT_AUTHOR_DATE="2026-11-01T10:00:00Z" GIT_COMMITTER_DATE="2026-11-01T10:00:00Z" \
    git -c user.name=t -c user.email=t@t commit -q -m "feat: initial"

  # Commit 2 (2026-11-04, +3 días <= 7d): re-toca a.ts y pnpm-lock.yaml
  echo "v2" > src/a.ts
  echo "lock2" > pnpm-lock.yaml
  git add .
  GIT_AUTHOR_DATE="2026-11-04T10:00:00Z" GIT_COMMITTER_DATE="2026-11-04T10:00:00Z" \
    git -c user.name=t -c user.email=t@t commit -q -m "fix: adjust a"

  # Commit 3 (2026-11-11, +10 días > 7d desde commit 1): toca b.ts fuera de ventana de 7d
  echo "v2" > src/b.ts
  git add .
  GIT_AUTHOR_DATE="2026-11-11T10:00:00Z" GIT_COMMITTER_DATE="2026-11-11T10:00:00Z" \
    git -c user.name=t -c user.email=t@t commit -q -m "feat: evolve b"

  # Commit 4 (2026-11-12, +1 día): Revert commit tocando c.ts
  echo "rev" > src/c.ts
  git add .
  GIT_AUTHOR_DATE="2026-11-12T10:00:00Z" GIT_COMMITTER_DATE="2026-11-12T10:00:00Z" \
    git -c user.name=t -c user.email=t@t commit -q -m 'Revert "feat: bad change"'
)

# Pares no excluidos: (c1,a), (c1,b), (c2,a), (c3,b), (c4,c) -> 5 pares totales.
# Solo (c1,a) es re-tocado dentro de 7d por (c2,a) -> 1/5 = 20.0%.
# Reverts: 1/4 = 25.0%.
run_in "$REPO" --window 7
check "rework 7d: sale 0" test "$CODE" -eq 0
check "rework 7d: analiza 4 commits" contains "$OUT" "Commits no-merge analizados**: 4"
check "rework 7d: 1/4 reverts (25.0%)" contains "$OUT" "Reverts**: 1/4 (25.0%)"
check "rework 7d: 1/5 pares retrabajados (20.0%)" contains "$OUT" "1/5 pares (20.0%)"
check "rework 7d: excluye pnpm-lock.yaml" lacks "$OUT" "pnpm-lock.yaml"
check "rework 7d: incluye nota de proxy" contains "$OUT" "proxy a nivel de archivo"
check "rework 7d: reporta src/a.ts en top" contains "$OUT" '`src/a.ts`: 1 re-toque(s)'

# Con ventana de 14 días, (c1,b) -> (c3,b) también cuenta -> 2/5 = 40.0%
run_in "$REPO" --window 14
check "rework 14d: 2/5 pares (40.0%)" contains "$OUT" "2/5 pares (40.0%)"

# --since 2026-11-10 solo ve commits 3 y 4 -> 2 commits, 1 revert (50.0%), 0/2 retrabajo
run_in "$REPO" --since 2026-11-10
check "--since: analiza 2 commits" contains "$OUT" "Commits no-merge analizados**: 2"
check "--since: 1/2 reverts (50.0%)" contains "$OUT" "Reverts**: 1/2 (50.0%)"
check "--since: 0/2 pares (0.0%)" contains "$OUT" "0/2 pares (0.0%)"

# --window inválido -> sale 2
run_in "$REPO" --window 0
check "--window 0: sale 2" test "$CODE" -eq 2

echo "rework_rate_test: $passed passed, $failed failed"
(( failed == 0 ))
