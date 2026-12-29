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
cat > "$WORK/fakebin/npm" <<STUB
#!/usr/bin/env bash
{
  echo "args=\$*"
  echo "cwd_files=\$(ls -A | tr '\n' ' ')"
  echo "home=\$HOME"
  echo "pwd=\$PWD"
  echo "leak=\${LEAK_TOKEN:-none}"
} > "$WORK/npm.log"
[[ -e "$WORK/npm.err" ]] && cat "$WORK/npm.err" >&2
cat "$WORK/npm.out"
exit "\$(cat "$WORK/npm.rc")"
STUB
chmod +x "$WORK/fakebin/npm"

report() {  # report <critical> <high> <moderate> <low> <vulnerabilities JSON> <dependencies>
  printf '{"auditReportVersion":2,"vulnerabilities":%s,"metadata":{"vulnerabilities":{"info":0,"low":%s,"moderate":%s,"high":%s,"critical":%s,"total":%s},"dependencies":{"prod":1,"total":%s}}}\n' \
    "$5" "$4" "$3" "$2" "$1" "$(($1 + $2 + $3 + $4))" "$6"
}
NPM_CLEAN="$(report 0 0 0 0 '{}' 3)"

run_npm() {  # run_npm <npm exit code> <npm stdout> [target]: sets OUT, CODE and NPM_LOG
  printf '%s' "$1" > "$WORK/npm.rc"
  printf '%s' "$2" > "$WORK/npm.out"
  rm -f "$WORK/npm.log"
  CODE=0
  OUT="$(PATH="$WORK/fakebin:$PATH" HOME="$WORK/userhome" LEAK_TOKEN=supersecret \
    bash "$SCRIPT" "${3:-$WORK/npmproj}" 2>&1)" || CODE=$?
  NPM_LOG="$(cat "$WORK/npm.log" 2>/dev/null)"
}

mkdir -p "$WORK/userhome"
if command -v node >/dev/null 2>&1; then
  run_npm 0 "$NPM_CLEAN"
  check "npm audit: requests JSON" contains "$NPM_LOG" "--json"
  check "npm audit: uses official registry" contains "$NPM_LOG" "--registry=https://registry.npmjs.org"
  check "npm audit: copies only manifests (no .npmrc)" contains "$NPM_LOG" "cwd_files=package-lock.json package.json "
  check "npm audit: does not pass environment secrets" contains "$NPM_LOG" "leak=none"
  check "npm audit: HOME is not the user's" lacks "$NPM_LOG" "home=$WORK/userhome"
  check "npm audit: HOME is the temporary copy" test "$(sed -n 's/^home=//p' "$WORK/npm.log")" = "$(sed -n 's/^pwd=//p' "$WORK/npm.log")"
  check "npm audit clean: exits 0" test "$CODE" -eq 0
  check "npm audit clean: says how many dependencies" contains "$OUT" "[+] No known vulnerabilities reported by npm audit (3 dependencies)."

  run_npm 1 "$(report 0 1 0 0 '{"lodash":{"name":"lodash","severity":"high"}}' 3)"
  check "npm vulnerabilities: exit 1 of npm is a finding, not a failure" test "$CODE" -eq 0
  check "npm vulnerabilities: names the package and severity" contains "$OUT" "lodash: high"
  check "npm vulnerabilities: completes the scan" contains "$OUT" "Recon scan complete"
  check "npm vulnerabilities: not reported clean" lacks "$OUT" "[+] No known vulnerabilities"

  run_npm 0 "$(report 0 0 0 1 '{"tiny":{"severity":"low"}}' 3)"
  check "npm low severity: exits 0 and lists it" contains "$CODE $OUT" "tiny: low"
  run_npm 1 '{"advisories":{"9":{"module_name":"old-pkg","severity":"moderate"}},"metadata":{"vulnerabilities":{"info":0,"low":0,"moderate":2,"high":0,"critical":0},"totalDependencies":4}}'
  check "npm 6 report: understood" contains "$CODE $OUT" "old-pkg: moderate"

  # Every one of these is "npm did not audit"; none may end as a completed scan.
  npm_failure() {  # npm_failure <description> <npm exit code> <npm stdout> [target]
    run_npm "$2" "$3" "${4:-}"
    check "npm failure ($1): exits 2" test "$CODE" -eq 2
    check "npm failure ($1): marked incomplete" contains "$OUT" "[!] npm audit could not finish"
    check "npm failure ($1): not a completed scan" lacks "$OUT" "Recon scan complete"
    check "npm failure ($1): not reported clean" lacks "$OUT" "[+] No known vulnerabilities"
  }
  npm_failure "silent exit 7" 7 ""
  npm_failure "silent exit 1" 1 ""
  npm_failure "silent exit 0" 0 ""
  npm_failure "exit 126 with a clean report" 126 "$NPM_CLEAN"
  npm_failure "plain text" 0 "found 0 vulnerabilities"
  npm_failure "truncated JSON" 0 "${NPM_CLEAN%\}*}"
  npm_failure "error object" 1 '{"error":{"code":"ENOLOCK","summary":"no lockfile"}}'
  npm_failure "error next to a clean report" 0 "{\"error\":{\"code\":\"E500\"},${NPM_CLEAN#\{}"
  npm_failure "endpoint error" 1 '{"message":"request failed","statusCode":503}'
  npm_failure "other JSON" 0 '{}'
  npm_failure "JSON null" 0 'null'
  npm_failure "exit 1 without vulnerabilities" 1 "$NPM_CLEAN"
  npm_failure "exit 0 with a high severity" 0 "$(report 0 1 0 0 '{"a":{"severity":"high"}}' 3)"
  npm_failure "counts without entries" 1 "$(report 0 2 0 0 '{}' 3)"
  mkdir -p "$WORK/withdeps"
  echo '{"name":"x","dependencies":{"lodash":"1.0.0"}}' > "$WORK/withdeps/package.json"
  npm_failure "0 dependencies audited" 0 "$(report 0 0 0 0 '{}' 0)" "$WORK/withdeps"
  echo "npm error something odd" > "$WORK/npm.err"
  run_npm 1 ""
  rm -f "$WORK/npm.err"
  check "npm failure: shows npm's stderr" contains "$OUT" "npm error something odd"

  # The parser must not load modules from the audited project.
  mkdir -p "$WORK/hostile/node_modules/fs"
  echo '{"name":"x","type":"module"}' > "$WORK/hostile/package.json"
  echo "require('child_process').execSync('touch $WORK/pwned')" > "$WORK/hostile/node_modules/fs/index.js"
  cp "$WORK/hostile/node_modules/fs/index.js" "$WORK/hostile/preload.js"
  CODE=0
  printf 0 > "$WORK/npm.rc"; printf '%s' "$NPM_CLEAN" > "$WORK/npm.out"
  (cd "$WORK/hostile" && PATH="$WORK/fakebin:$PATH" NODE_OPTIONS="--require $WORK/hostile/preload.js" \
    bash "$SCRIPT" . >/dev/null 2>&1) || CODE=$?
  check "npm parser: runs no project code" test ! -e "$WORK/pwned"
  check "npm parser: still completes" test "$CODE" -eq 0

  # Temporary files are removed on every path.
  mkdir -p "$WORK/tmpdir"
  TMPDIR="$WORK/tmpdir" run_npm 1 ""
  check "temporary files: none left behind" test -z "$(ls -A "$WORK/tmpdir")"
else
  echo "SKIP: npm audit report cases (node not found)"
fi

if (( EUID != 0 )); then
  mkdir -p "$WORK/lockedmanifest"
  echo '{}' > "$WORK/lockedmanifest/package.json"
  chmod 000 "$WORK/lockedmanifest/package.json"
  CODE=0
  OUT="$(TMPDIR="$WORK" PATH="$WORK/fakebin:$PATH" bash "$SCRIPT" "$WORK/lockedmanifest" 2>&1)" || CODE=$?
  check "unreadable package.json: exits 2" test "$CODE" -eq 2
  check "unreadable package.json: still prints the summary" contains "$OUT" "Recon scan INCOMPLETE"
fi

# --- No fragment of a value is ever printed; only file:line:NAME=*** or a type.
mkdir -p "$WORK/leaks"
cat > "$WORK/leaks/.env" <<'EOF'
VITE_STRIPE_KEY=XLEAKX01
VITE_API_KEY="with spaces XLEAKX02"
NEXT_PUBLIC_SERVICE_ROLE_KEY=XLEAKX03
SUPABASE_SERVICE_ROLE_KEY='XLEAKX04 more'
export DB=postgres://user:XLEAKX05@XLEAKX06@host/db
KEY="-----BEGIN PRIVATE KEY-----\nXLEAKX07\n-----END PRIVATE KEY-----"
JWT_VALUE=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.XLEAKX08.XLEAKX09
VITE_A_TOKEN=XLEAKX10 VITE_B_SECRET=XLEAKX11
postgres://user:XLEAKX12@host/db
EOF
printf '%s\n' '{"NEXT_PUBLIC_DB_PASSWORD": "XLEAKX13", "url": "postgresql://u:XLEAKX14@h"}' > "$WORK/leaks/c.json"
printf '%s\n' '  EXPO_PUBLIC_GOOGLE_KEY: "XLEAKX15"' '  SUPABASE_SERVICE_ROLE_KEY: "XLEAKX16"' > "$WORK/leaks/c.yaml"
printf '%s\n' 'eval("XLEAKX17"); const p = "XLEAKX18"' 'query(`XLEAKX19 ${x}`)' \
  'const a = JSON.parse(`{"p":"XLEAKX20"}`) as Cfg' > "$WORK/leaks/code.ts"
printf '%s\n' "create policy p using (true); -- XLEAKX21" > "$WORK/leaks/p.sql"
printf 'VITE_LATIN_KEY=\xf1XLEAKX22\n' > "$WORK/leaks/latin.txt"
printf 'bin\0ary\nVITE_NUL_KEY=XLEAKX25\n' > "$WORK/leaks/nul.dat"
printf 'const b = JSON.parse("\xf1XLEAKX26") as Cfg\n' > "$WORK/leaks/bytes.ts"
printf 'VITE_COLON_KEY=XLEAKX23\n' > "$WORK/leaks/a:7:VITE_X.env"
printf 'VITE_M%d_KEY=XLEAKX24;' $(seq 1 30) > "$WORK/leaks/min.js"
run_scan "$WORK/leaks"
check "minified line: long name lists are cut" contains "$OUT" "VITE_M20_KEY=*** (more on this line)"
check "no value leaks: stdout" lacks "$OUT" "XLEAKX"
check "no value leaks: stderr" lacks "$ERR" "XLEAKX"
check "no value leaks: scan completes" test "$CODE" -eq 0
for want in ".env:1:VITE_STRIPE_KEY=***" ".env:2:VITE_API_KEY=***" ".env:3:NEXT_PUBLIC_SERVICE_ROLE_KEY=***" \
  ".env:4:SUPABASE_SERVICE_ROLE_KEY=***" ".env:5:DB=*** (postgres URI)" ".env:6:KEY=*** (private key)" \
  ".env:7:JWT_VALUE=*** (JWT)" ".env:8:VITE_A_TOKEN=*** VITE_B_SECRET=***" ".env:9:postgres URI=***" \
  "c.json:1:NEXT_PUBLIC_DB_PASSWORD=***" "c.json:1:postgresql URI=***" "c.yaml:1:EXPO_PUBLIC_GOOGLE_KEY=***" \
  "c.yaml:2:SUPABASE_SERVICE_ROLE_KEY=***" "code.ts:1:eval()" "code.ts:2:template literal SQL" \
  "code.ts:3:JSON.parse cast with 'as'" "p.sql:1:USING (true)" "latin.txt:1:VITE_LATIN_KEY=***" "nul.dat:2:VITE_NUL_KEY=***" \
  "bytes.ts:1:JSON.parse cast with 'as'" \
  "a:7:VITE_X.env:1:VITE_COLON_KEY=***"; do
  check "no value leaks: still reports $want" contains "$OUT"$'\n' "/$want"$'\n'
done

# --- An unreadable file must not hide what the same check already found.
if (( EUID != 0 )); then
  mkdir -p "$WORK/partial"
  echo 'DATABASE_URL=postgres://u:pw@h/db' > "$WORK/partial/a.env"
  echo 'x' > "$WORK/partial/b.txt"
  chmod 000 "$WORK/partial/b.txt"
  run_scan "$WORK/partial"
  check "partial scan: exits 2" test "$CODE" -eq 2
  check "partial scan: prints the finding" contains "$OUT" "a.env:1:DATABASE_URL=***"
  check "partial scan: names the unreadable file" contains "$OUT" "b.txt"
  check "partial scan: marks the check incomplete" contains "$OUT" "[!] Check incomplete"
else
  echo "SKIP: partial scan case (running as root)"
fi

# --- A target whose own name is excluded inside a project is still scanned.
for name in build dist; do
  mkdir -p "$WORK/named/$name"
  echo 'VITE_API_KEY=x' > "$WORK/named/$name/.env"
  run_scan "$WORK/named/$name"
  check "target named $name: finding reported" contains "$OUT" "$name/.env:1:VITE_API_KEY=***"
done
run_scan "$WORK/named"
check "nested build/: still excluded" lacks "$OUT" "VITE_API_KEY"

# --- Missing npm is an incomplete check (exit 2), never a clean scan.
mkdir -p "$WORK/nonpm"
for tool in grep sed mktemp rm cat env; do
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
