#!/usr/bin/env bash
# Detecta la herramienta de mutation testing del proyecto y genera (u opcionalmente ejecuta)
# un comando incremental acotado a los archivos de producción modificados respecto a --base.
#
# Uso:
#   mutation-scope.sh [--base REF] [--include REGEX] [--tool auto|stryker|mutmut|pitest|cargo-mutants] [--run] [-h]
#
# Opciones:
#   --base REF        Referencia git base (por defecto: origin/main, o main si no existe).
#   --include REGEX   Filtra los archivos cambiados por expresión regular extendida (ERE).
#   --tool NOMBRE     Fuerza la herramienta: auto (defecto), stryker, mutmut, pitest, cargo-mutants.
#   --run             Ejecuta el comando generado (por defecto solo imprime el plan y comando).
#   -h, --help        Muestra esta ayuda.
#
# Códigos de salida:
#   0  Comando generado (o ejecutado con éxito), o no hay archivos de producción cambiados.
#   1  Falló la ejecución con --run.
#   2  Error de uso, falta git, no existe la referencia base, --run no puede acotar la herramienta
#      (mutmut, Gradle) o no se pudo generar el diff para cargo-mutants.
#   3  No se detectó ninguna herramienta de mutation testing configurada.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

BASE=""
INCLUDE=""
TOOL="auto"
DO_RUN=0

while (( $# )); do
  case "$1" in
    --base)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --base requiere un argumento." >&2; exit 2; }
      BASE="$1"
      ;;
    --base=*) BASE="${1#--base=}" ;;
    --include)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --include requiere una expresión regular." >&2; exit 2; }
      INCLUDE="$1"
      ;;
    --include=*) INCLUDE="${1#--include=}" ;;
    --tool)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --tool requiere un valor." >&2; exit 2; }
      TOOL="$1"
      ;;
    --tool=*) TOOL="${1#--tool=}" ;;
    --run) DO_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Error: opción desconocida: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

case "$TOOL" in
  auto|stryker|mutmut|pitest|cargo-mutants) ;;
  *)
    echo "Error: herramienta no soportada: $TOOL (usa auto|stryker|mutmut|pitest|cargo-mutants)." >&2
    exit 2
    ;;
esac

if [[ -n "$INCLUDE" ]]; then
  _inc_rc=0
  printf '' | grep -Eq -- "$INCLUDE" 2>/dev/null || _inc_rc=$?
  if (( _inc_rc >= 2 )); then
    echo "Error: --include no es una expresión regular válida: $INCLUDE" >&2
    exit 2
  fi
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Error: el directorio actual no es un repositorio git." >&2
  exit 2
fi

if [[ -z "$BASE" ]]; then
  if git rev-parse --verify --quiet "origin/main^{commit}" >/dev/null; then
    BASE="origin/main"
  elif git rev-parse --verify --quiet "main^{commit}" >/dev/null; then
    BASE="main"
  else
    echo "Error: no se encontró 'origin/main' ni 'main'. Especifica --base <ref>." >&2
    exit 2
  fi
else
  if ! git rev-parse --verify --quiet "${BASE}^{commit}" >/dev/null; then
    echo "Error: la referencia base '$BASE' no existe en este repositorio." >&2
    exit 2
  fi
fi

detect_tool() {
  if compgen -G "stryker.conf*" >/dev/null || compgen -G "stryker.config*" >/dev/null \
     || ( [[ -f package.json ]] && grep -q '"@stryker-mutator/core"' package.json 2>/dev/null ); then
    echo "stryker"
    return 0
  fi
  if ( [[ -f pom.xml ]] && grep -q "pitest" pom.xml 2>/dev/null ) \
     || ( [[ -f build.gradle ]] && grep -q "pitest" build.gradle 2>/dev/null ) \
     || ( [[ -f build.gradle.kts ]] && grep -q "pitest" build.gradle.kts 2>/dev/null ); then
    echo "pitest"
    return 0
  fi
  if ( [[ -f pyproject.toml ]] && grep -q "mutmut" pyproject.toml 2>/dev/null ) \
     || ( [[ -f setup.cfg ]] && grep -q "mutmut" setup.cfg 2>/dev/null ); then
    echo "mutmut"
    return 0
  fi
  if [[ -f .cargo/mutants.toml ]] || ( [[ -f Cargo.toml ]] && command -v cargo-mutants >/dev/null 2>&1 ); then
    echo "cargo-mutants"
    return 0
  fi
  return 1
}

if [[ "$TOOL" == "auto" ]]; then
  if ! TOOL="$(detect_tool)"; then
    cat >&2 <<'EOF'
Error: no se detectó ninguna herramienta de mutation testing en este proyecto.
Sugerencias de instalación según stack:
  - JS/TS:  pnpm add -D @stryker-mutator/core && pnpm exec stryker init
  - Python: pip install mutmut  (y configurar [tool.mutmut] en pyproject.toml)
  - Java:   agregar plugin org.pitest:pitest-maven (pom.xml) o info.solidsoft.pitest (build.gradle)
  - Rust:   cargo install cargo-mutants
EOF
    exit 3
  fi
fi

is_test_file() {
  local f="$1"
  local base="${f##*/}"
  local lower="${f,,}"
  local lower_base="${base,,}"
  [[ "$lower" == *"/__tests__/"* || "$lower" == "__tests__/"* ]] && return 0
  [[ "$lower" == *"/tests/"* || "$lower" == "tests/"* ]] && return 0
  [[ "$lower" == *"/test/"* || "$lower" == "test/"* ]] && return 0
  [[ "$lower" == *"src/test/"* ]] && return 0
  [[ "$lower_base" == *".test."* || "$lower_base" == *".spec."* ]] && return 0
  [[ "$lower_base" == *"_test."* || "$lower_base" == "test_"* ]] && return 0
  [[ "$base" == *Test.java || "$base" == *Tests.java || "$base" == *IT.java ]] && return 0
  [[ "$base" == *Test.kt || "$base" == *Spec.kt ]] && return 0
  return 1
}

matches_ext() {
  local f="$1"
  case "$TOOL" in
    stryker)
      [[ "$f" == *.ts || "$f" == *.tsx || "$f" == *.js || "$f" == *.jsx || "$f" == *.mjs || "$f" == *.cjs ]]
      ;;
    mutmut)
      [[ "$f" == *.py ]]
      ;;
    pitest)
      [[ "$f" == *.java || "$f" == *.kt ]]
      ;;
    cargo-mutants)
      [[ "$f" == *.rs ]]
      ;;
  esac
}

MERGE_BASE="$(git merge-base "$BASE" HEAD 2>/dev/null || printf '%s' "$BASE")"
# Con -z, git no entrecomilla los nombres con ñ, espacios o comillas.
RAW_FILES=()
NEW_FILES=()
while IFS= read -r -d '' f; do
  RAW_FILES+=("$f")
done < <(git diff --relative --name-only -z --diff-filter=AMR "$MERGE_BASE" || true)
TRACKED_COUNT=${#RAW_FILES[@]}
while IFS= read -r -d '' f; do
  RAW_FILES+=("$f")
done < <(git ls-files --others --exclude-standard -z)

FILES=()
for i in "${!RAW_FILES[@]}"; do
  f="${RAW_FILES[$i]}"
  matches_ext "$f" || continue
  is_test_file "$f" && continue
  if [[ -n "$INCLUDE" ]]; then
    if ! printf '%s\n' "$f" | grep -Eq -- "$INCLUDE"; then
      continue
    fi
  fi
  FILES+=("$f")
  if (( i >= TRACKED_COUNT )); then NEW_FILES+=("$f"); fi
done

if (( ${#FILES[@]} == 0 )); then
  echo "Herramienta: $TOOL"
  echo "Base: $BASE"
  echo "No hay archivos de producción cambiados que coincidan con el filtro."
  exit 0
fi

# Escribe un argumento de forma segura para copiar y pegar el comando impreso.
shell_quote() {
  local quote="'"
  if [[ "$1" =~ ^[A-Za-z0-9_./,@%+=:-]+$ ]]; then
    printf '"%s"' "$1"
  else
    printf "'%s'" "${1//$quote/$quote\\$quote$quote}"
  fi
}

# cargo-mutants compara las rutas del diff con la raíz del workspace de Cargo.
cargo_root() {
  local top dir found=""
  top="$(git rev-parse --show-toplevel)"
  dir="$(pwd -P)"
  while :; do
    if [[ -f "$dir/Cargo.toml" ]]; then
      [[ -n "$found" ]] || found="$dir"
      if grep -Eq '^[[:space:]]*\[workspace[].]' "$dir/Cargo.toml"; then found="$dir"; break; fi
    fi
    [[ "$dir" != "$top" && "$dir" != "/" ]] || break
    dir="$(dirname "$dir")"
  done
  printf '%s' "${found:-$(pwd -P)}"
}

# Escribe en $1/scope.diff el cambio de FILES relativo a $2, incluidos los que no tienen git add.
# Usa una copia del índice y un almacén de objetos temporal: no modifica nada en el .git del usuario.
write_cargo_diff() {
  local tmp="$1" root="$2" index objects f here
  local -a paths=() new_paths=()
  here="$(pwd -P)"
  index="$(git rev-parse --git-path index)" || return 1
  objects="$(cd "$(git rev-parse --git-path objects)" && pwd -P)" || return 1
  if [[ -f "$index" ]]; then cp "$index" "$tmp/index" || return 1; fi
  mkdir "$tmp/objects" || return 1
  for f in "${FILES[@]}"; do paths+=("$here/$f"); done
  for f in ${NEW_FILES[@]+"${NEW_FILES[@]}"}; do new_paths+=("$here/$f"); done
  (
    export GIT_INDEX_FILE="$tmp/index" GIT_OBJECT_DIRECTORY="$tmp/objects"
    export GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects${GIT_ALTERNATE_OBJECT_DIRECTORIES:+:$GIT_ALTERNATE_OBJECT_DIRECTORIES}"
    cd "$root" || exit 1
    if (( ${#new_paths[@]} )); then
      git --literal-pathspecs add --intent-to-add -- "${new_paths[@]}" || exit 1
    fi
    git --literal-pathspecs -c core.quotePath=false diff --relative --no-color --no-ext-diff --no-textconv --text \
      --src-prefix=a/ --dst-prefix=b/ "$MERGE_BASE" -- "${paths[@]}"
  ) > "$tmp/scope.diff" || return 1
  [[ -s "$tmp/scope.diff" ]]
}

js_runner_prefix() {
  if [[ -f pnpm-lock.yaml ]]; then
    echo "pnpm exec"
  elif [[ -f yarn.lock ]]; then
    echo "yarn"
  else
    echo "npx"
  fi
}

java_to_fqcn() {
  local f="$1"
  local rel="$f"
  rel="${rel#*src/main/java/}"
  rel="${rel#*src/main/kotlin/}"
  rel="${rel%.java}"
  rel="${rel%.kt}"
  printf '%s' "${rel//\//.}"
}

echo "Herramienta: $TOOL"
echo "Base: $BASE"
echo "Archivos objetivo (${#FILES[@]}):"
for f in "${FILES[@]}"; do
  echo "  - $f"
done

case "$TOOL" in
  stryker)
    PREFIX="$(js_runner_prefix)"
    MUTATE_LIST="$(IFS=,; echo "${FILES[*]}")"
    CMD="$PREFIX stryker run --incremental --mutate $(shell_quote "$MUTATE_LIST")"
    echo "Reporte esperado: reports/mutation/mutation.json (habilitar reporter 'json' en stryker.config)"
    echo "Comando:"
    echo "  $CMD"
    if (( DO_RUN )); then
      read -r -a PREFIX_ARR <<< "$PREFIX"
      "${PREFIX_ARR[@]}" stryker run --incremental --mutate "$MUTATE_LIST"
    fi
    ;;

  mutmut)
    PY_PATHS=""
    for f in "${FILES[@]}"; do
      if [[ -n "$PY_PATHS" ]]; then
        PY_PATHS+=", "
      fi
      toml="${f//\\/\\\\}"
      PY_PATHS+="\"${toml//\"/\\\"}\""
    done
    echo "Reporte esperado: salida de 'mutmut results' y 'mutmut show <id>'"
    echo "Configuración sugerida en pyproject.toml (mutmut v3 acota desde configuración):"
    echo "  [tool.mutmut]"
    echo "  source_paths = [$PY_PATHS]"
    echo "Comando:"
    echo "  mutmut run"
    if (( DO_RUN )); then
      echo "Error: mutmut no permite acotar por archivos desde la CLI; --run ejecutaría todo el proyecto (contradice el alcance incremental). Configura [tool.mutmut] source_paths o ejecuta 'mutmut run' manualmente." >&2
      exit 2
    fi
    ;;

  pitest)
    FQCNS=()
    for f in "${FILES[@]}"; do
      FQCNS+=("$(java_to_fqcn "$f")")
    done
    FQCN_CSV="$(IFS=,; echo "${FQCNS[*]}")"
    if [[ -f pom.xml ]]; then
      CMD="mvn test-compile org.pitest:pitest-maven:mutationCoverage -DtargetClasses=$(shell_quote "$FQCN_CSV")"
      echo "Reporte esperado: target/pit-reports/"
      echo "Comando:"
      echo "  $CMD"
      if (( DO_RUN )); then
        mvn test-compile org.pitest:pitest-maven:mutationCoverage "-DtargetClasses=$FQCN_CSV"
      fi
    else
      echo "Reporte esperado: build/reports/pitest/"
      echo "Clases FQCN objetivo para configurar en pitest { targetClasses = [...] }:"
      for c in "${FQCNS[@]}"; do
        echo "  - $c"
      done
      echo "Comando:"
      echo "  ./gradlew pitest"
      if (( DO_RUN )); then
        echo "Error: con Gradle, pitest no recibe el alcance por CLI en este plan; --run ejecutaría todo el proyecto. Configura targetClasses en build.gradle o ejecuta ./gradlew pitest manualmente." >&2
        exit 2
      fi
    fi
    ;;

  cargo-mutants)
    QUOTED=""
    ROOT_DIR="$(cargo_root)"
    HERE="$(pwd -P)"
    GIT_CMD="git"
    if [[ "$ROOT_DIR" != "$HERE" ]]; then GIT_CMD="git -C $(shell_quote "$ROOT_DIR")"; fi
    for f in "${FILES[@]}"; do
      f="$HERE/$f"
      QUOTED+=" $(shell_quote "${f#"$ROOT_DIR"/}")"
    done
    echo "Reporte esperado: mutants.out/"
    echo "Comando:"
    echo "  cargo mutants --in-diff <archivo-diff>"
    echo "  (ejemplo: cargo mutants --in-diff <($GIT_CMD diff --relative $MERGE_BASE --$QUOTED))"
    if (( ${#NEW_FILES[@]} > 0 )); then
      echo "  Aviso: hay ${#NEW_FILES[@]} archivo(s) sin 'git add'; el ejemplo no los incluye. --run sí los incluye."
    fi
    if (( DO_RUN )); then
      DIFF_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cargo-mutants-diff.XXXXXX")"
      DIFF_DIR="$(cd "$DIFF_DIR" && pwd -P)"
      trap 'rm -rf "$DIFF_DIR"' EXIT
      if ! write_cargo_diff "$DIFF_DIR" "$ROOT_DIR"; then
        echo "Error: no se pudo generar el diff para cargo-mutants; no se ejecutó ninguna mutación." >&2
        exit 2
      fi
      cargo mutants --in-diff "$DIFF_DIR/scope.diff"
    fi
    ;;
esac
