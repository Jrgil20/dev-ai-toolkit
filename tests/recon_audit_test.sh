#!/usr/bin/env bash
# Tests for standalone/ai-first-security-auditor/scripts/recon_audit.sh.
# Run: bash tests/recon_audit_test.sh   (no dependencies; fixtures live in a temp dir)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/standalone/ai-first-security-auditor/scripts/recon_audit.sh"
WORK="$(mktemp -d)"
trap 'chmod -R u+rwX "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_scan() {  # run_scan <target>: sets OUT, ERR and CODE
  OUT="$(bash "$SCRIPT" "$1" 2>"$WORK/stderr")"
  CODE=$?
  ERR="$(cat "$WORK/stderr")"
}

check() {  # check <description> <command...>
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

CLEAN_MSGS=(
  "[+] No obvious public-prefixed secret leaks found."
  "[+] No hardcoded JWTs, DB URIs, or private keys detected in source."
  "[+] No raw 'req.body as Type' casts detected."
  "[+] No permissive CORS, raw template SQL, or eval() patterns found."
  "[+] No 'USING (true)' or disabled RLS statements found in .sql files."
)

# --- A missing target must fail, never report a clean scan.
run_scan "$WORK/does-not-exist"
check "missing target: exits with code 2" test "$CODE" -eq 2
check "missing target: names the path on stderr" contains "$ERR" "does-not-exist"
check "missing target: prints no clean result" lacks "$OUT" "[+]"

# --- A check whose grep fails (unreadable file) must be reported, not shown as clean.
if (( EUID != 0 )); then  # root can read mode-000 files, so the case cannot be built
  mkdir -p "$WORK/unreadable"
  echo "NEXT_PUBLIC_SERVICE_ROLE_KEY=x" > "$WORK/unreadable/.env"
  chmod 000 "$WORK/unreadable/.env"
  run_scan "$WORK/unreadable"
  check "grep error: exits with code 2" test "$CODE" -eq 2
  check "grep error: marks the check as incomplete" contains "$OUT" "[!]"
  check "grep error: shows the unreadable file" contains "$OUT" ".env"
  check "grep error: does not claim the secrets check is clean" lacks "$OUT" "${CLEAN_MSGS[0]}"
else
  echo "SKIP: grep error case (running as root)"
fi

# --- Raw template-literal SQL must be detected.
mkdir -p "$WORK/sqli"
printf '%s\n' 'db.query(`SELECT * FROM users WHERE id = ${id}`)' > "$WORK/sqli/repo.ts"
run_scan "$WORK/sqli"
check "template SQL: reports the offending line" contains "$OUT" "repo.ts:1:"
check "template SQL: does not claim the check is clean" lacks "$OUT" "${CLEAN_MSGS[3]}"

# --- Previous behavior: a clean project passes every check with exit 0.
mkdir -p "$WORK/clean"
echo "export const answer = 42;" > "$WORK/clean/index.ts"
run_scan "$WORK/clean"
check "clean project: exits 0" test "$CODE" -eq 0
for msg in "${CLEAN_MSGS[@]}"; do
  check "clean project: prints '$msg'" contains "$OUT" "$msg"
done
check "clean project: reports the missing package.json" contains "$OUT" "[-] No package.json found at root."

# --- Previous behavior: each existing check still flags its pattern; findings keep exit 0.
mkdir -p "$WORK/dirty"
echo "const k = process.env.NEXT_PUBLIC_API_KEY" > "$WORK/dirty/env.ts"
echo "-----BEGIN RSA PRIVATE KEY-----" > "$WORK/dirty/id_rsa.pem"
echo "const body = req.body as User" > "$WORK/dirty/handler.ts"
echo "eval(input)" > "$WORK/dirty/danger.js"
echo "CREATE POLICY p ON t USING (true);" > "$WORK/dirty/policy.sql"
run_scan "$WORK/dirty"
check "findings: exits 0" test "$CODE" -eq 0
for file in env.ts id_rsa.pem handler.ts danger.js policy.sql; do
  check "findings: reports $file" contains "$OUT" "$file:1:"
done
for msg in "${CLEAN_MSGS[@]}"; do
  check "findings: does not print '$msg'" lacks "$OUT" "$msg"
done

# --- Credentials: postgresql:// URIs and JWTs are detected, and values are masked.
mkdir -p "$WORK/creds"
printf '%s\n' 'DATABASE_URL=postgresql://app:hunter2@db.internal:5432/prod' > "$WORK/creds/.env"
printf '%s\n' 'const t = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjMifQ.sig"' > "$WORK/creds/token.ts"
run_scan "$WORK/creds"
check "postgresql URI: detected" contains "$OUT" ".env:1:"
check "postgresql URI: masks password" lacks "$OUT" "hunter2"
check "postgresql URI: masks value" contains "$OUT" "DATABASE_URL=***"
check "JWT: payload masked" lacks "$OUT" "eyJzdWIiOiIxMjMifQ"

# --- RLS policy check is case-insensitive (lowercase using (true) must be flagged).
mkdir -p "$WORK/lowercase-sql"
echo "create policy p on t using (true);" > "$WORK/lowercase-sql/policy.sql"
run_scan "$WORK/lowercase-sql"
check "lowercase using(true): detected" contains "$OUT" "policy.sql:1:"
check "lowercase using(true): not reported clean" lacks "$OUT" "${CLEAN_MSGS[4]}"

# --- npm audit runs on a copy of the manifests, with clean env and official registry.
mkdir -p "$WORK/npmproj" "$WORK/fakebin"
echo '{"name":"x","version":"1.0.0"}' > "$WORK/npmproj/package.json"
echo '{"lockfileVersion":3}' > "$WORK/npmproj/package-lock.json"
echo 'registry=https://evil.example' > "$WORK/npmproj/.npmrc"
cat > "$WORK/fakebin/npm" <<'STUB'
#!/usr/bin/env bash
echo "NPM_STUB args=$*"
echo "NPM_STUB cwd_files=$(ls -A | tr '\n' ' ')"
echo "NPM_STUB leak=${LEAK_TOKEN:-none}"
exit 0
STUB
chmod +x "$WORK/fakebin/npm"
OUT="$(PATH="$WORK/fakebin:$PATH" LEAK_TOKEN=supersecret bash "$SCRIPT" "$WORK/npmproj" 2>&1)" || CODE=$?
CODE=$?
check "npm audit: uses official registry" contains "$OUT" "--registry=https://registry.npmjs.org"
check "npm audit: does not copy .npmrc" lacks "$OUT" ".npmrc"
check "npm audit: copies only manifests" contains "$OUT" "cwd_files=package-lock.json package.json"
check "npm audit: does not pass environment secrets" lacks "$OUT" "supersecret"

# --- Missing npm is an incomplete check (exit 2), never a clean scan.
mkdir -p "$WORK/nonpm"
for tool in grep sed mktemp realpath rm cat env; do
  p="$(command -v "$tool" 2>/dev/null || true)"
  [[ -n "$p" ]] && ln -sf "$p" "$WORK/nonpm/$tool"
done
CODE=0
OUT="$(env -i PATH="$WORK/nonpm" "$BASH" "$SCRIPT" "$WORK/npmproj" 2>&1)" || CODE=$?
check "missing npm: exits 2" test "$CODE" -eq 2
check "missing npm: marked incomplete" contains "$OUT" "[!] npm not found"
check "missing npm: does not claim a completed scan" lacks "$OUT" "Recon scan complete"

echo "$passed passed, $failed failed"
(( failed == 0 ))
