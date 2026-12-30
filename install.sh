#!/usr/bin/env bash
# Instala los skills y subagentes en Claude Code vía symlinks.
# El repo queda como única fuente de verdad: `git pull` actualiza todo.
#
# Uso:
#   ./install.sh                       # nivel usuario (~/.claude/): skills generales
#   ./install.sh --project             # proyecto actual (./.claude/)
#   ./install.sh --project --stack auto            # SOLO los packs del stack detectado en el proyecto
#   ./install.sh --project --stack supabase,react  # SOLO los packs elegidos a mano
#   ./install.sh --project --stack auto --with-base  # packs + todo lo general en el proyecto
#   ./install.sh --list-stacks         # qué packs por stack existen y qué skills traen
#   ./install.sh --no-vendor           # omite vendor/ (copias de terceros)
#   ./install.sh --no-external         # omite external/ (submódulos de terceros)
#   ./install.sh --dry-run             # muestra qué haría, sin tocar nada
#
# Packs por stack (external/): skills oficiales de Supabase, Netlify y Vercel/React.
# Son para PROYECTOS QUE USAN ESA HERRAMIENTA, por eso no se instalan por defecto:
# se piden con --stack (idealmente junto con --project). Con --project --stack se
# instalan SOLO los packs en el proyecto, porque lo general ya vive en ~/.claude
# (así no aparece duplicado); --with-base lo incluye igual. Solo se descargan los
# submódulos que hacen falta. Qué skill pertenece a qué stack se define en
# .gitmodules (clave toolkit-skills = "<carpeta-del-skill>:<stack> ...").
#
# Política de colisión (igual que docs/agent-installation-spec.md):
#   - Si el destino ya es un symlink a este repo → se deja (OK).
#   - Si existe otra cosa con ese nombre → se omite con [WARN]; nunca se sobreescribe.
# standalone/ no se enlaza: esos skills se instalan aparte (ver su README).
set -euo pipefail
unset CDPATH   # con CDPATH, `cd` imprime la ruta y corrompe REPO_DIR

_SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$_SOURCE" ]]; do
  _DIR="$(cd -P "$(dirname "$_SOURCE")" && pwd)"
  _SOURCE="$(readlink "$_SOURCE")"
  [[ "$_SOURCE" != /* ]] && _SOURCE="$_DIR/$_SOURCE"
done
REPO_DIR="$(cd -P "$(dirname "$_SOURCE")" && pwd)"
BASE="$HOME/.claude"
WITH_VENDOR=1
WITH_EXTERNAL=1
DRY_RUN=0
STACK_ARG=""
LIST_STACKS=0
PROJECT=0
WITH_BASE=0

trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }

# Recorta cada elemento de la lista ANTES de validarla: un valor en blanco no puede
# acabar equivaliendo a "sin --stack" (instalaría todo lo general).
set_stack() {
  local rest="$1," item; local -a items=()
  while [[ -n "$rest" ]]; do
    item="$(trim "${rest%%,*}")"; rest="${rest#*,}"
    [[ -z "$rest" && -z "$item" && ${#items[@]} -gt 0 ]] && break   # coma final: se tolera
    items+=("$item")
  done
  if [[ ${#items[@]} -eq 1 && ( -z "${items[0]}" || "${items[0]}" == -* ) ]]; then
    echo "Error: --stack requiere un valor (auto|supabase,netlify,vercel,react)." >&2; exit 2
  fi
  for item in "${items[@]}"; do
    [[ -n "$item" ]] || { echo "Error: --stack contiene un valor vacío." >&2; exit 2; }
    [[ "$item" != *[[:space:]]* ]] || { echo "Error: stack desconocido '$item'." >&2; exit 2; }
  done
  STACK_ARG="$(IFS=,; printf '%s' "${items[*]}")"
}

while (( $# )); do
  case "$1" in
    --project)     BASE="$(pwd)/.claude"; PROJECT=1 ;;
    --with-base)   WITH_BASE=1 ;;
    --no-vendor)   WITH_VENDOR=0 ;;
    --no-external) WITH_EXTERNAL=0 ;;
    --dry-run)     DRY_RUN=1 ;;
    --list-stacks) LIST_STACKS=1 ;;
    --stack)
      shift
      set_stack "${1-}" ;;
    --stack=*)     set_stack "${1#--stack=}" ;;
    -h|--help)     sed -n '2,27p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 2 ;;
  esac
  shift
done

_own_skills=("$REPO_DIR"/skills/*/SKILL.md)
if [[ ! -f "${_own_skills[0]}" ]]; then
  echo "Error: no hay skills en $REPO_DIR/skills (¿instalación corrupta?)." >&2; exit 1
fi

gm() { git -C "$REPO_DIR" config -f .gitmodules "$@" 2>/dev/null || true; }

# Lista "path<TAB>skill<TAB>stack" de todos los skills declarados en external/.
external_entries() {
  [[ -f "$REPO_DIR/.gitmodules" ]] || return 0
  gm --get-regexp '^submodule\..*\.path$' | while read -r key sub_path; do
    [[ "$sub_path" == external/* ]] || continue
    name="${key#submodule.}"; name="${name%.path}"
    spec="$(gm --get "submodule.$name.toolkit-skills")"
    if [[ -z "$spec" ]]; then
      printf '%s\t*\tgeneral\n' "$sub_path"      # sin declaración: todos, como generales
    else
      for pair in $spec; do printf '%s\t%s\t%s\n' "$sub_path" "${pair%%:*}" "${pair##*:}"; done
    fi
  done
}

# Detección de dependencias. Los archivos del proyecto son datos: nunca se ejecuta nada
# suyo. `python3 -I` es obligatorio: sin él, el directorio actual y PYTHONPATH entran en
# sys.path y un json.py del proyecto se ejecutaría, incluso con --dry-run.

# Respaldo sin python3: claves de las secciones de dependencias de package.json.
pkg_deps_awk() {
  LC_ALL=C awk '
    BEGIN { n = split("dependencies devDependencies peerDependencies optionalDependencies", a, " ")
            for (i = 1; i <= n; i++) section[a[i]] = 1 }
    { if (NR == 1) sub(/^\357\273\277/, "")
      len = length($0)
      for (i = 1; i <= len; i++) {
        c = substr($0, i, 1)
        if (instr) {
          if (esc) { esc = 0; str = str c }
          else if (c == "\\") { esc = 1; str = str c }
          else if (c == "\"") instr = 0
          else str = str c
        }
        else if (c == "\"") { instr = 1; str = "" }
        else if (c == "{" || c == "[") { depth++; kind[depth] = c }
        else if (c == "}" || c == "]") depth--
        else if (c == ":") {
          if (depth == 1) top = str
          else if (depth == 2 && kind[2] == "{" && (top in section)) print str
        }
      }
    }' package.json
}

# Lista los nombres de dependencias declarados en package.json (no palabras clave ni scripts).
pkg_deps() {
  [[ -f package.json ]] || return 0
  if ! command -v python3 >/dev/null 2>&1; then pkg_deps_awk; return; fi
  python3 -I - <<'PY'
import json
import sys
try:
    with open("package.json", encoding="utf-8-sig") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError("no es un objeto JSON")
except Exception as exc:
    print(f"  [WARN] no se pudo leer package.json ({type(exc).__name__}); no se usa para detectar stacks.",
          file=sys.stderr)
    raise SystemExit(0)
for section in ("dependencies", "devDependencies", "peerDependencies", "optionalDependencies"):
    deps = data.get(section)
    if isinstance(deps, dict):
        for name in deps:
            if name and not any(ch.isspace() for ch in name):
                print(name)
PY
}

# Respaldo sin tomllib (Python < 3.11) o sin python3: lee las tablas y listas habituales
# de pyproject.toml. No cubre dependencias escritas como tabla en línea ({a = [...]}).
pyproject_specs_awk() {
  LC_ALL=C awk '
    function poetry(full) {
      if (match(full, /^tool\.poetry\.(group\.[^.]+\.)?(dev-)?dependencies\./)) {
        full = substr(full, RLENGTH + 1); sub(/\..*/, "", full); print full
      }
    }
    function scan(s,   i, c, q, len) {   # recorre un valor; depth y ml persisten entre líneas
      len = length(s); i = 1
      while (i <= len) {
        if (ml != "") {                  # dentro de una cadena de varias líneas
          if (substr(s, i, 3) == ml) { ml = ""; i += 3 } else i++
          continue
        }
        c = substr(s, i, 1)
        if (c == "#") return
        if (c == "\"" || c == "\047") {
          if (substr(s, i, 3) == c c c) { ml = c c c; i += 3; continue }
          q = ""; i++
          while (i <= len && substr(s, i, 1) != c) {
            if (c == "\"" && substr(s, i, 1) == "\\") { q = q substr(s, i, 1); i++ }
            q = q substr(s, i, 1); i++
          }
          if (want && depth == 1) print q
        }
        else if (c == "[" || c == "{") depth++
        else if (c == "]" || c == "}") depth--
        i++
      }
    }
    { if (NR == 1) sub(/^\357\273\277/, "")
      if (ml != "" || depth > 0) { scan($0); next }
      line = $0; sub(/^[ \t]+/, "", line)
      if (line == "" || line ~ /^#/) next
      if (line ~ /^\[/) {
        sub(/\].*/, "", line); gsub(/[][ \t"\047]/, "", line)
        table = line; poetry(table); next
      }
      eq = index(line, "="); if (!eq) next
      key = substr(line, 1, eq - 1); gsub(/[ \t"\047]/, "", key)
      full = (table == "" ? key : table "." key)
      poetry(full)
      want = (full ~ /^project\.dependencies$/ || full ~ /^project\.optional-dependencies\.[^.]+$/ ||
              full ~ /^dependency-groups\.[^.]+$/ || full ~ /^tool\.uv\.dev-dependencies$/ ||
              full ~ /^tool\.pdm\.dev-dependencies\.[^.]+$/)
      depth = 0; scan(substr(line, eq + 1))
    }' pyproject.toml
}

# Requisitos declarados en pyproject.toml, uno por línea (PEP 621, PEP 735, Poetry, uv y PDM).
pyproject_specs() {
  [[ -f pyproject.toml ]] || return 0
  local rc=3
  if command -v python3 >/dev/null 2>&1; then
    rc=0
    python3 -I - <<'PY' || rc=$?
import sys
try:
    import tomllib
except ImportError:
    raise SystemExit(3)
try:
    with open("pyproject.toml", "rb") as fh:
        data = tomllib.loads(fh.read().decode("utf-8-sig"))
except Exception as exc:
    print(f"  [WARN] no se pudo leer pyproject.toml ({type(exc).__name__}); no se usa para detectar stacks.",
          file=sys.stderr)
    raise SystemExit(0)


def table(*path):
    node = data
    for key in path:
        node = node.get(key) if isinstance(node, dict) else None
    return node if isinstance(node, dict) else {}


lists = [table("project").get("dependencies"), table("tool", "uv").get("dev-dependencies")]
for groups in (table("project", "optional-dependencies"), table("dependency-groups"),
               table("tool", "pdm", "dev-dependencies")):
    lists.extend(groups.values())
specs = [item for items in lists if isinstance(items, list) for item in items if isinstance(item, str)]
poetry = ("tool", "poetry")
specs += list(table(*poetry, "dependencies")) + list(table(*poetry, "dev-dependencies"))
for group in table(*poetry, "group"):
    specs += list(table(*poetry, "group", group, "dependencies"))
for spec in specs:
    print(" ".join(spec.split()))
PY
  fi
  if (( rc == 3 )); then pyproject_specs_awk; return; fi
  return "$rc"
}

# Nombres normalizados (PEP 503) de las dependencias Python. El nombre se ancla al inicio
# del requisito: ni comentarios, ni 'my-supabase', ni opciones de pip cuentan.
py_deps() {
  {
    if [[ -f requirements.txt ]]; then cat requirements.txt; echo; fi
    pyproject_specs
  } | LC_ALL=C awk '
    { sub(/^\357\273\277/, ""); sub(/\r$/, ""); sub(/^[ \t]+/, "")
      if (!match($0, /^[A-Za-z0-9][A-Za-z0-9._-]*/)) next
      name = substr($0, 1, RLENGTH); rest = substr($0, RLENGTH + 1)
      if (rest != "" && rest !~ /^[[<>=!~;@( \t]/) next
      gsub(/[-_.]+/, "-", name); print tolower(name)
    }'
}

# Detecta stacks en el directorio actual (el proyecto donde corres el script).
detect_stacks() {
  local found=() deps pydeps
  deps="$(pkg_deps)"
  pydeps="$(py_deps)"
  if [[ -f supabase/config.toml ]] || grep -q '^@supabase/' <<<"$deps" \
     || grep -qxF 'supabase' <<<"$pydeps"; then found+=(supabase); fi
  if [[ -f netlify.toml || -d .netlify ]] || grep -qE '^(netlify-cli$|netlify$|@netlify/)' <<<"$deps"; then found+=(netlify); fi
  if [[ -f vercel.json || -d .vercel ]] || grep -qxF 'vercel' <<<"$deps"; then found+=(vercel); fi
  if grep -qxF 'react' <<<"$deps"; then found+=(react); fi
  (IFS=,; echo "${found[*]:-}")
}

if (( LIST_STACKS )); then
  echo "Packs por stack disponibles (instálalos en proyectos que usen esa herramienta):"
  external_entries | awk -F'\t' '$3!="general"{s[$3]=s[$3] "  - " $2 "  (" $1 ")\n"} END{for(k in s) printf "\n[%s]\n%s", k, s[k]}'
  echo ""; echo "Uso: ./install.sh --project --stack auto   |   --stack supabase,netlify,vercel,react"
  exit 0
fi

if [[ -n "$STACK_ARG" && "$STACK_ARG" != "auto" ]]; then
  IFS=',' read -r -a _stacks_req <<< "$STACK_ARG"
  _stacks_known="$(external_entries | awk -F'\t' '$3!="general"{print $3}' | sort -u | paste -sd, -)"
  for _s in "${_stacks_req[@]}"; do
    if [[ ",$_stacks_known," != *",$_s,"* ]]; then
      echo "Error: stack desconocido '$_s'. Disponibles: ${_stacks_known:-ninguno}." >&2
      exit 2
    fi
  done
fi

STACKS="general"
if [[ "$STACK_ARG" == "auto" ]]; then
  detected="$(detect_stacks)"
  echo "Stacks detectados en $(pwd): ${detected:-ninguno}"
  [[ -n "$detected" ]] && STACKS="general,$detected"
elif [[ -n "$STACK_ARG" ]]; then
  STACKS="general,$STACK_ARG"
fi
# Con --project --stack, por defecto solo los packs (lo general ya está en ~/.claude).
STACK_ONLY=0
if (( PROJECT )) && [[ -n "$STACK_ARG" ]] && (( ! WITH_BASE )); then
  STACK_ONLY=1
  STACKS="${STACKS#general}"; STACKS="${STACKS#,}"
  if [[ -z "$STACKS" ]]; then
    echo "No se detectó ningún stack conocido en $(pwd); nada que instalar."
    echo "Elige a mano con --stack supabase,netlify,vercel,react (ver --list-stacks)."
    exit 0
  fi
fi
wants_stack() { [[ ",$STACKS," == *",$1,"* ]]; }

installed=0; skipped=0; ok=0

link() {  # link <origen> <destino> <etiqueta>
  local src="$1" dest="$2" label="$3"
  if [[ -L "$dest" && ( "$(readlink "$dest")" == "$src" || "$dest" -ef "$src" ) ]]; then
    echo "  [OK]   $label ya enlazado"; ok=$((ok + 1)); return
  fi
  if [[ -L "$dest" && ! -e "$dest" ]]; then
    echo "  [WARN] $label: '$dest' es un enlace roto → $(readlink "$dest"). Repáralo con: ln -sfn '$src' '$dest' (o elimínalo); se omite."
    skipped=$((skipped + 1)); return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    echo "  [WARN] $label: ya existe '$dest' (no apunta a este repo). Se omite."
    skipped=$((skipped + 1)); return
  fi
  if (( DRY_RUN )); then
    echo "  [DRY]  $label → $dest"
  else
    ln -s "$src" "$dest"; echo "  [NEW]  $label → $dest"
  fi
  installed=$((installed + 1))
}

skill_name() {  # nombre declarado en el frontmatter (puede diferir de la carpeta)
  local n; n="$(sed -n 's/^name:[[:space:]]*//p' "$1/SKILL.md" | head -1 | tr -d "\"'")"
  echo "${n:-$(basename "$1")}"
}

echo "Instalando en: $BASE$( (( DRY_RUN )) && echo ' (dry-run)') · stacks: $STACKS"
(( DRY_RUN )) || mkdir -p "$BASE/skills"
(( DRY_RUN || STACK_ONLY )) || mkdir -p "$BASE/agents"

dirs=()
(( STACK_ONLY )) || dirs+=("$REPO_DIR/skills")
(( WITH_VENDOR && ! STACK_ONLY )) && dirs+=("$REPO_DIR/vendor")

for dir in "${dirs[@]+"${dirs[@]}"}"; do
  echo ""; echo "$(basename "$dir")/"
  for skill in "$dir"/*/; do
    [[ -f "$skill/SKILL.md" ]] || continue
    skill="${skill%/}"
    link "$skill" "$BASE/skills/$(basename "$skill")" "skill $(basename "$skill")"
  done
done

# external/: skills de terceros como submódulos git (siguen al upstream).
if (( WITH_EXTERNAL )); then
  declare -A needed=()            # submódulos con al menos un skill pedido
  while IFS=$'\t' read -r sub_path skill stack; do
    wants_stack "$stack" && needed["$sub_path"]=1
  done < <(external_entries)

  if (( ${#needed[@]} )); then
    echo ""; echo "external/"
    for sub_path in $(printf '%s\n' "${!needed[@]}" | sort); do
      if [[ ! -e "$REPO_DIR/$sub_path/.git" ]]; then
        if (( DRY_RUN )); then
          echo "  [DRY]  descargaría el submódulo $sub_path"; continue
        fi
        echo "  [INIT] descargando submódulo $sub_path ..."
        if ! git -C "$REPO_DIR" submodule update --init -- "$sub_path"; then
          echo "  [WARN] no se pudo descargar $sub_path (¿sin red?). Se omite."
          skipped=$((skipped + 1)); continue
        fi
      fi
    done
    while IFS=$'\t' read -r sub_path skill stack; do
      wants_stack "$stack" || continue
      [[ -e "$REPO_DIR/$sub_path/.git" ]] || continue
      if [[ "$skill" == "*" ]]; then
        candidates=("$REPO_DIR/$sub_path"/skills/*/ "$REPO_DIR/$sub_path/")
      else
        candidates=("$REPO_DIR/$sub_path/skills/$skill/")
      fi
      for dir in "${candidates[@]}"; do
        [[ -f "$dir/SKILL.md" ]] || { [[ "$skill" != "*" ]] && echo "  [WARN] $sub_path: no existe skills/$skill/SKILL.md"; continue; }
        dir="${dir%/}"; name="$(skill_name "$dir")"
        link "$dir" "$BASE/skills/$name" "skill $name [$stack] ($sub_path)"
      done
    done < <(external_entries)
  fi

  if [[ "$STACKS" == "general" ]]; then
    stacks_avail="$(external_entries | awk -F'\t' '$3!="general"{print $3}' | sort -u | paste -sd, -)"
    [[ -n "$stacks_avail" ]] && echo "" && echo "  Packs por stack disponibles ($stacks_avail): solo para proyectos que usan esas herramientas." \
      && echo "  Instálalos desde el proyecto con: $REPO_DIR/install.sh --project --stack auto"
  fi
fi

if (( ! STACK_ONLY )); then
  echo ""; echo "adapters/claude-code/agents/"
  agents_found=0
  for agent in "$REPO_DIR"/adapters/claude-code/agents/*.md; do
    [[ -f "$agent" ]] || continue
    agents_found=$((agents_found + 1))
    name="$(basename "$agent")"
    link "$agent" "$BASE/agents/$name" "agent ${name%.md}"
  done
  if (( agents_found == 0 )); then
    echo "  [WARN] no se encontraron agentes en $REPO_DIR/adapters/claude-code/agents/ (¿instalación corrupta?)" >&2
  fi
fi

echo ""
echo "Resumen: $installed nuevos, $ok ya estaban, $skipped omitidos por colisión."
echo "Verifica en Claude Code con: /skills  y  /agents"
echo "¿Un error o una idea? Dile a tu agente: «quiero colaborar con dev-ai-toolkit» (nada se envía sin tu aprobación)."
