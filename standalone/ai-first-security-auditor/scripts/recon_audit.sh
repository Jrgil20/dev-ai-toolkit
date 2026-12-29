#!/usr/bin/env bash
# AI-First Security Audit - Automated Local Reconnaissance Script
# Scans TypeScript/Node.js/React/Expo/Supabase/Docker projects for common AI-generated security flaws.
#
# Findings are printed as file:line:LABEL only, never with source text: an unmasked value could be a secret.
#
# Exit codes: 0 = scan completed (findings, if any, are printed above the summary)
#             2 = the target is not a readable directory, or a check could not finish;
#                 a check that could not finish is marked [!] and is never reported as clean,
#                 and whatever it found before failing is still printed.
# Env: RECON_SKIP_NPM_AUDIT=1 skips the network dependency audit (reported as skipped, not clean).
# Requires: Bash 4+, grep. The dependency audit also needs npm and node (npm itself runs on node).

set -euo pipefail

TARGET_DIR="${1:-.}"
if [[ ! -d "$TARGET_DIR" || ! -r "$TARGET_DIR" || ! -x "$TARGET_DIR" ]]; then
  echo "[!] Target is not a readable directory: $TARGET_DIR" >&2
  exit 2
fi
# grep runs from inside the target, so a target named build/ or dist/ is not excluded by its own name.
TARGET_ABS="$(unset CDPATH; cd -- "$TARGET_DIR" && pwd -P)"

# Every temporary file lives here, so the trap always removes them all.
WORK_TMP="$(mktemp -d)"
trap 'rm -rf "$WORK_TMP"' EXIT
GREP_ERRORS="$WORK_TMP/grep.err"
OUT_TMP="$WORK_TMP/grep.out"
INCOMPLETE_CHECKS=0

# The matched text never leaves these functions: they return fixed labels and variable names.
PUBLIC_NAME_RE='(VITE_|EXPO_PUBLIC_|NEXT_PUBLIC_|REACT_APP_)[A-Z0-9_]*(SECRET|KEY|PRIVATE|SERVICE_ROLE|PASSWORD|TOKEN|DATABASE_URL)[A-Z0-9_]*'
SERVICE_NAME_RE='SUPABASE_SERVICE_ROLE[A-Z0-9_]*'
ASSIGN_RE='^[[:space:]]*["'\'']?\]?[[:space:]]*[:=]'

# names_in <regex> <text>: sets LABEL to every matching variable name ("NAME=***" when it has a value).
names_in() {
  local regex="$1" rest="$2" name count=0
  LABEL=""
  while [[ "$rest" =~ $regex ]]; do
    if (( ++count > 20 )); then LABEL+=" (more on this line)"; break; fi  # minified files
    name="${BASH_REMATCH[0]}"
    rest="${rest#*"$name"}"
    if [[ "$rest" =~ $ASSIGN_RE ]]; then name+="=***"; fi
    LABEL+="${LABEL:+ }$name"
  done
}

label_public() { names_in "$PUBLIC_NAME_RE" "$1"; }

label_credential() {
  local text="$1" key="" kinds="" names
  local key_re='^[[:space:]]*(export[[:space:]]+|const[[:space:]]+|let[[:space:]]+|var[[:space:]]+|-[[:space:]]+)?["'\'']?([A-Za-z_][A-Za-z0-9_]*)["'\'']?[[:space:]]*[:=](.?.?)'
  if [[ "$text" =~ $key_re && "${BASH_REMATCH[3]}" != "//" ]]; then key="${BASH_REMATCH[2]}"; fi
  names_in "$SERVICE_NAME_RE" "$text"; names="$LABEL"
  if [[ "$text" == *postgres://* ]]; then kinds+="${kinds:+, }postgres URI"; fi
  if [[ "$text" == *postgresql://* ]]; then kinds+="${kinds:+, }postgresql URI"; fi
  if [[ "$text" == *eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9* ]]; then kinds+="${kinds:+, }JWT"; fi
  if [[ "$text" == *"PRIVATE KEY-----"* ]]; then kinds+="${kinds:+, }private key"; fi
  LABEL="$names"
  if [[ -n "$kinds" ]]; then
    if [[ -z "$names" && -n "$key" ]]; then LABEL="$key=*** ($kinds)"
    elif [[ -n "$names" ]]; then LABEL="$names ($kinds)"
    else LABEL="$kinds=***"; fi
  fi
}

label_cast() {
  LABEL=""
  if [[ "$1" == *req.* ]]; then LABEL="request data cast with 'as'"; fi
  if [[ "$1" == *JSON.parse* ]]; then LABEL+="${LABEL:+, }JSON.parse cast with 'as'"; fi
}

label_code() {
  local query_re='query\([[:space:]]*`'
  LABEL=""
  if [[ "$1" == *origin:* || "$1" == *"cors()"* ]]; then LABEL="permissive CORS"; fi
  if [[ "$1" == *dangerouslySetInnerHTML* ]]; then LABEL+="${LABEL:+, }dangerouslySetInnerHTML"; fi
  if [[ "$1" == *"eval("* ]]; then LABEL+="${LABEL:+, }eval()"; fi
  if [[ "$1" == *"new Function("* ]]; then LABEL+="${LABEL:+, }new Function()"; fi
  if [[ "$1" =~ $query_re ]]; then LABEL+="${LABEL:+, }template literal SQL"; fi
}

label_rls() {
  local text="${1,,}"
  LABEL=""
  if [[ "$text" == *using* ]]; then LABEL="USING (true)"; fi
  if [[ "$text" == *"with check"* ]]; then LABEL+="${LABEL:+, }WITH CHECK (true)"; fi
  if [[ "$text" == *"disable row level security"* ]]; then LABEL+="${LABEL:+, }RLS disabled"; fi
}

# print_findings <label-function>: reads "file<NUL>line:text" records, so a ':' in a file name is harmless.
print_findings() {
  local LC_ALL=C file record
  while IFS= read -r -d '' file && { IFS= read -r record || [[ -n "$record" ]]; }; do
    "$1" "${record#*:}"
    file="${TARGET_DIR%/}/${file#./}"
    printf '  %s:%s:%s\n' "${file//[[:cntrl:]]/?}" "${record%%:*}" "${LABEL:-match}"
  done <"$OUT_TMP"
}

# run_check [-i] <label-function> <clean-message> <pattern> [grep options...]
# grep exit codes: 0 = matches (printed), 1 = no matches, 2 = error (unreadable files, bad pattern...).
# LC_ALL=C and -a keep lines with invalid UTF-8 or NUL bytes in the scan.
run_check() {
  local -a gopts=(-rnEa --null)
  if [[ "${1:-}" == "-i" ]]; then gopts+=(-i); shift; fi
  local labeler="$1" clean_msg="$2" pattern="$3"; shift 3
  local status=0
  (cd -- "$TARGET_ABS" && LC_ALL=C grep "${gopts[@]}" "$@" -e "$pattern" .) >"$OUT_TMP" 2>"$GREP_ERRORS" || status=$?
  print_findings "$labeler"
  case "$status" in
    0) ;;
    1) echo "  [+] $clean_msg" ;;
    *)
      echo "  [!] Check incomplete (grep exit $status): some files could not be scanned."
      sed 's/^/      /' "$GREP_ERRORS"
      INCOMPLETE_CHECKS=$((INCOMPLETE_CHECKS + 1))
      ;;
  esac
}

# Reads `npm audit --json`. Runs on node builtins only, from / and with an empty environment.
# Exits 0 when the report is well formed and agrees with npm's exit code; 1 otherwise.
# shellcheck disable=SC2016
AUDIT_PARSER='
const fs = require("fs");
const fail = (why) => { console.log("      " + why); process.exit(1); };
const isObj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const clean = (v) => String(v).replace(/[^\x20-\x7e]/g, "?").slice(0, 200);
const [reportPath, manifestPath, rc] = process.argv.slice(1);
let report, manifest;
try { report = JSON.parse(fs.readFileSync(reportPath, "utf8")); } catch { fail("npm did not return valid JSON."); }
try { manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8").replace(/^\uFEFF/, "")); } catch { fail("package.json is not valid JSON."); }
if (!isObj(report) || !isObj(manifest)) fail("unexpected JSON shape.");
if ("error" in report) fail("npm reported an error instead of an audit.");
const entries = report.auditReportVersion === undefined ? report.advisories : report.vulnerabilities;
const meta = report.metadata;
if (!isObj(entries) || !isObj(meta) || !isObj(meta.vulnerabilities)) fail("the JSON is not an audit report.");
const levels = ["critical", "high", "moderate", "low", "info"];
const counts = levels.map((l) => meta.vulnerabilities[l]);
if (!counts.every((n) => Number.isInteger(n) && n >= 0)) fail("the audit report has no valid severity counts.");
const total = counts.reduce((a, b) => a + b, 0);
const names = Object.keys(entries);
if (report.auditReportVersion === undefined ? (names.length === 0) !== (total === 0) : names.length !== total)
  fail("the severity counts do not match the listed vulnerabilities.");
const deps = isObj(meta.dependencies) ? meta.dependencies.total : meta.totalDependencies;
if (!Number.isInteger(deps) || deps < 0) fail("the audit report does not say how many dependencies it covered.");
if (deps === 0 && isObj(manifest.dependencies) && Object.keys(manifest.dependencies).length > 0)
  fail("npm audited 0 dependencies, but package.json declares some.");
for (const name of names) {
  const e = isObj(entries[name]) ? entries[name] : {};
  console.log("  " + clean(e.module_name || name) + ": " + clean(e.severity || "unknown severity"));
}
const failing = counts[0] + counts[1] + counts[2] > 0;
if (failing !== (rc === "1")) fail("npm exit code " + clean(rc) + " does not match the reported severities.");
if (total === 0) console.log("  [+] No known vulnerabilities reported by npm audit (" + deps + " dependencies).");
else console.log("  npm audit: " + total + " vulnerable package(s) (" + levels.map((l, i) => l + ": " + counts[i]).join(", ") + ").");
'

audit_incomplete() {
  echo "  [!] $1"
  INCOMPLETE_CHECKS=$((INCOMPLETE_CHECKS + 1))
}

run_npm_audit() {
  if ! command -v npm >/dev/null 2>&1; then
    audit_incomplete "npm not found: dependency audit could not run."
    return 0
  fi
  if ! command -v node >/dev/null 2>&1; then
    audit_incomplete "node not found: the npm audit report could not be read."
    return 0
  fi
  # Audit only a copy of the manifests, with a clean environment and the official registry.
  # The target's .npmrc, lifecycle scripts and environment variables never reach npm.
  local audit_dir="$WORK_TMP/npm" lock audit_rc=0
  mkdir "$audit_dir"
  for lock in package.json package-lock.json npm-shrinkwrap.json; do
    if [[ "$lock" != package.json && ! -e "$TARGET_ABS/$lock" ]]; then continue; fi
    if ! cp "$TARGET_ABS/$lock" "$audit_dir/$lock" 2>/dev/null; then
      audit_incomplete "npm audit could not run: $lock is not readable."
      return 0
    fi
  done
  (
    cd "$audit_dir" && env -i PATH="$PATH" HOME="$audit_dir" \
      npm audit --json --production --audit-level=moderate --registry=https://registry.npmjs.org
  ) >"$WORK_TMP/audit.json" 2>"$WORK_TMP/audit.err" || audit_rc=$?
  # npm exits 1 both for vulnerabilities and for failures; only a coherent report tells them apart.
  if (( audit_rc > 1 )) || ! (
    cd / && env -i PATH="$PATH" node -e "$AUDIT_PARSER" "$WORK_TMP/audit.json" "$audit_dir/package.json" "$audit_rc"
  ) 2>/dev/null; then
    audit_incomplete "npm audit could not finish (exit $audit_rc)."
    sed -n '1,20s/^/      /p' "$WORK_TMP/audit.err"
  fi
}

echo "=================================================================="
echo "[*] AI-First Security Auditor - Reconnaissance Scan"
echo "[*] Target Directory: $TARGET_ABS"
echo "=================================================================="

echo ""
echo "[1/6] Scanning for Exposed Secrets in Public Frontend Env Prefixes..."
run_check label_public "No obvious public-prefixed secret leaks found." \
  "(VITE_|EXPO_PUBLIC_|NEXT_PUBLIC_|REACT_APP_)[A-Z0-9_]*(SECRET|KEY|PRIVATE|SERVICE_ROLE|PASSWORD|TOKEN|DATABASE_URL)" \
  --exclude-dir={node_modules,.git,dist,build,.next,.expo}

echo ""
echo "[2/6] Scanning for Hardcoded Credentials, JWTs, and Private Keys..."
run_check label_credential "No hardcoded JWTs, DB URIs, or private keys detected in source." \
  "(eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9|SUPABASE_SERVICE_ROLE|postgres(ql)?://[^[:space:]]+:[^[:space:]]+@|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----)" \
  --exclude-dir={node_modules,.git,dist,build,.next,.expo} \
  --exclude="*.lock" --exclude="package-lock.json"

echo ""
echo "[3/6] Scanning for Unsafe TypeScript Assertions & Missing Boundary Validation..."
run_check label_cast "No raw 'req.body as Type' casts detected." \
  "(req\.(body|query|params)[[:space:]]+as[[:space:]]+[A-Z]|JSON\.parse\([^)]+\)[[:space:]]+as[[:space:]]+)" \
  --include="*.ts" --include="*.tsx" \
  --exclude-dir={node_modules,.git,dist,build}

echo ""
echo "[4/6] Scanning for Permissive CORS, Eval, and Dangerous DOM/SQL Patterns..."
# The template-SQL branch matches a literal "\${" (escaped for both bash and ERE): query(`... ${
run_check label_code "No permissive CORS, raw template SQL, or eval() patterns found." \
  "(origin:[[:space:]]*['\"]\*['\"]|cors\(\)|dangerouslySetInnerHTML|eval\(|new Function\(|query\([[:space:]]*\`[^\`]*\\\$\{)" \
  --include="*.ts" --include="*.tsx" --include="*.js" --include="*.jsx" \
  --exclude-dir={node_modules,.git,dist,build}

echo ""
echo "[5/6] Scanning SQL Migrations for Permissive RLS Policies (USING (true))..."
run_check -i label_rls "No 'USING (true)' or disabled RLS statements found in .sql files." \
  "(USING[[:space:]]*\([[:space:]]*true[[:space:]]*\)|WITH CHECK[[:space:]]*\([[:space:]]*true[[:space:]]*\)|DISABLE ROW LEVEL SECURITY)" \
  --include="*.sql" \
  --exclude-dir={node_modules,.git}

echo ""
echo "[6/6] Auditing NPM Dependencies for Known CVEs..."
if [[ -n "${RECON_SKIP_NPM_AUDIT:-}" ]]; then
  echo "  [-] npm audit skipped (RECON_SKIP_NPM_AUDIT is set); dependency audit not run."
elif [[ -e "$TARGET_ABS/package.json" || -L "$TARGET_ABS/package.json" ]]; then
  run_npm_audit
else
  echo "  [-] No package.json found at root."
fi

echo ""
echo "=================================================================="
if (( INCOMPLETE_CHECKS > 0 )); then
  echo "[!] Recon scan INCOMPLETE: $INCOMPLETE_CHECKS check(s) could not finish (marked [!] above)."
  echo "=================================================================="
  exit 2
fi
echo "[*] Recon scan complete. Feed findings into the Risk Matrix."
echo "=================================================================="
