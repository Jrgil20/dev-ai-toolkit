#!/usr/bin/env bash
# Tests para scripts/toolkit.py: vigencia, CATALOG.md, fechas de agentes, submódulos y tipos.
# Usa un kit de prueba en un directorio temporal, nunca los skills reales ni sus fechas: así
# editar un skill no puede romper esta suite. Las fechas son relativas a HOY.
# Ejecución: bash tests/toolkit_test.sh (sin red; requiere python3 con PyYAML y git).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1
export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
mkdir -p "$HOME"

passed=0
failed=0

# check <descripción> <código esperado> <subcadena o ''> <comando...>
check() {
  local desc="$1" want="$2" needle="$3" out code
  shift 3
  out="$("$@" 2>&1)"
  code=$?
  if [ "$code" -eq "$want" ] && [[ "$out" == *"$needle"* ]] && [[ "$out" != *Traceback* ]]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAIL: %s\n  esperado: rc=%s y «%s»; obtenido: rc=%s\n%s\n' \
      "$desc" "$want" "$needle" "$code" "$(printf '%s\n' "$out" | tail -n 6)"
  fi
}

# day <n>: hoy + n días en YYYY-MM-DD (sin `date -d`, que no existe en macOS).
day() { python3 -c 'import datetime as d,sys; print(d.date.today()+d.timedelta(int(sys.argv[1])))' "$1"; }
HOY="$(day 0)"

commit() { # commit <repo> <días desde hoy> <mensaje>
  local when; when="$(day "$2")T12:00:00+0000"
  git -C "$1" add -A && GIT_AUTHOR_DATE="$when" GIT_COMMITTER_DATE="$when" git -C "$1" commit -qm "$3"
}

# ---------------------------------------------------------------- kit de prueba
UP="$TMP/upstream"
mkdir -p "$UP/skills/remoto"
printf -- '---\nname: remoto\ndescription: Skill remoto.\n---\n\nCuerpo.\n' > "$UP/skills/remoto/SKILL.md"
git -C "$UP" init -q -b main
commit "$UP" -40 "v1"

BASE="$TMP/base"
mkdir -p "$BASE"/{scripts,skills/propio,standalone/suelto,vendor/copia,catalog,adapters/claude-code/agents}
cp "$ROOT/scripts/toolkit.py" "$BASE/scripts/"
own() { # own <carpeta> <nombre>
  cat > "$1/SKILL.md" <<EOF
---
name: $2
description: Skill de prueba.
metadata:
  added: "$(day -30)"
  updated: "$(day -20)"
  review-by: "$(day 100)"
  volatility: tooling
  status: active
  lang: es
  origin: own
---

Cuerpo.
EOF
}
own "$BASE/skills/propio" propio
own "$BASE/standalone/suelto" suelto
printf -- '---\nname: copia\ndescription: Copia.\n---\n\nCuerpo.\n' > "$BASE/vendor/copia/SKILL.md"
: > "$BASE/vendor/copia/LICENSE"
cat > "$BASE/vendor/copia/SOURCE.md" <<EOF
---
upstream-repo: "https://github.com/x/copia"
upstream-path: "."
upstream-commit: "abcdef0"
upstream-commit-date: "$(day -50)"
license: "MIT"
synced: "$(day -30)"
review-by: "$(day 60)"
modified: "no"
---
EOF
agent() { # agent <archivo> <nombre> <cuerpo>
  printf -- '---\nname: %s\ndescription: Agente.\nmodel: haiku\nskills:\n  - propio\n---\n\n%s\n' "$2" "$3" > "$1"
}
AGENTS=adapters/claude-code/agents
agent "$BASE/$AGENTS/uno.md" uno "Cuerpo del agente, bastante parecido entre copias."
cat > "$BASE/catalog/frontend-anti-slop.yaml" <<EOF
rules:
  - {id: lazy-install, label: A, text: a}
  - {id: context-isolation, label: B, text: b}
  - {id: priority-order, label: C, text: c}
layers:
  - {id: capa, title: Capa}
routing:
  never-combine: {heading: Nunca, items: [a]}
  allowed: {heading: Permitido, items: [b]}
entries:
  - id: recurso
    name: recurso
    repo: x/recurso
    layer: capa
    kind: skill
    license: MIT
    upstream-commit: "1234567"
    upstream-commit-date: "$(day -50)"
    verified: "$(day -30)"
    review-by: "$(day 45)"
    purpose: probar
    install: {cli: "echo no"}
    dependencies: [ninguna]
    when: nunca
    incompatible-with: [ninguno]
EOF
git -C "$BASE" init -q -b main
git -C "$BASE" -c protocol.file.allow=always submodule --quiet add -b main "$UP" external/remoto
pin="$(git -C "$UP" rev-parse --short=7 HEAD)"
cat > "$BASE/catalog/community.yaml" <<EOF
entries:
  - id: remoto
    repo: x/remoto
    kind: skill
    license: MIT
    upstream-commit: "$pin"
    upstream-commit-date: "$(day -40)"
    verified: "$(day -30)"
    review-by: "$(day 60)"
    vendored: []
    submodule: external/remoto
    recommended: [{name: remoto, why: prueba}]
    install: {}
EOF
(cd "$BASE" && python3 scripts/toolkit.py catalog --today "$(day -5)" >/dev/null) || { echo "FAIL: el kit de prueba no genera"; exit 1; }
commit "$BASE" -5 "alta del kit"

# fresh: copia nueva del kit y entra en ella.
n=0
fresh() { n=$((n + 1)); cp -R "$BASE" "$TMP/kit$n" && cd "$TMP/kit$n" || exit 1; }
tk() { python3 scripts/toolkit.py "$@"; }
sums() { cksum CATALOG.md catalog/agents.yaml 2>/dev/null; }
row() { grep "^| \[\`$1\`\]" CATALOG.md; }
unchanged() { [ "$(sums)" = "$1" ]; }
# edit <archivo> <expresión sed>: `sed -i` no es portable entre GNU y BSD.
edit() { sed "$2" "$1" > "$TMP/edit" && cat "$TMP/edit" > "$1"; }

# ---------------------------------------------------------------- vigencia
freshness_ok() {
  (cd "$BASE/scripts" && python3 - <<'PY'
import datetime as dt
import toolkit
d = dt.date(2026, 12, 2)
f = toolkit.freshness
assert f("2027-01-02", d, relative=False) == "✅ vigente"
assert f("2027-01-01", d, relative=False) == "⚠️ por vencer"
assert f("2026-12-02", d, relative=False) == "⚠️ por vencer"
assert f("2026-12-01", d, relative=False) == "⛔ vencido"
assert f("2026-12-20", d) == "⚠️ vence en 18 d"
assert f("2026-11-22", d) == "⛔ vencido (10 d)"
PY
  )
}
check "freshness relativo y estable" 0 "" freshness_ok

fresh
check "kit de prueba válido" 0 "Errores: 0" tk validate
check "--check con catálogo sincronizado" 0 "en sincronía" tk catalog --check
check "--check no usa días relativos" 1 "" grep -E 'vence en [0-9]|vencido \([0-9]' CATALOG.md
tk catalog --today "$(day -3)" >/dev/null
check "--check no depende del día en que se generó" 0 "en sincronía" tk catalog --check
check "--check --today en otro estado de vigencia falla" 1 "desactualizado" tk catalog --check --today "$(day 80)"

# Un elemento que pasa a "por vencer" después de generar no pone CI en rojo.
fresh
edit skills/propio/SKILL.md "s/review-by: .*/review-by: \"$(day 29)\"/"
tk catalog --today "$(day -3)" >/dev/null
check "generado hace 3 días: vigente" 0 "✅ vigente" row propio
check "--check usa la fecha del encabezado, no la de hoy" 0 "en sincronía" tk catalog --check
tk catalog >/dev/null
check "regenerado hoy: por vencer, sin días" 0 "| ⚠️ por vencer |" row propio

# Un skill editado hoy con fechas correctas no rompe nada.
fresh
edit skills/propio/SKILL.md "s/updated: .*/updated: \"$HOY\"/"
check "skill editado sin regenerar" 1 "desactualizado" tk catalog --check
tk catalog >/dev/null
check "skill editado y regenerado" 0 "en sincronía" tk catalog --check

# ---------------------------------------------------------------- --check detecta cambios
fresh
edit CATALOG.md 's/^| \[`propio`\]\(.*\) es |/| [`propio`]\1 en |/'
before="$(sums)"
check "--check detecta una fila editada" 1 "desactualizado" tk catalog --check
check "--check no escribe" 0 "" unchanged "$before"

header_case() { # header_case <descripción> <expresión sed> <mensaje>
  fresh
  edit CATALOG.md "$2"
  check "--check rechaza: $1" 1 "$3" tk catalog --check
}
header_case "texto añadido al encabezado" 's/^> Generado.*/& Texto inventado./' "desactualizado"
header_case "texto cambiado en el encabezado" 's/No editar a mano/Editar a mano/' "desactualizado"
header_case "encabezado ausente" '/^> Generado/d' "falta el encabezado"
header_case "encabezado repetido" '/^> Generado/{p;}' "repetido"
header_case "fecha imposible" 's/el \*\*[0-9-]*\*\*/el **2026-13-45**/' "fecha inválida"
header_case "fecha vacía" 's/el \*\*[0-9-]*\*\*/el ****/' "fecha inválida"
header_case "fecha futura" "s/el \*\*[0-9-]*\*\*/el **$(day 5)**/" "en el futuro"
fresh; : > CATALOG.md
check "--check rechaza un catálogo vacío" 1 "falta el encabezado" tk catalog --check
fresh; rm CATALOG.md
check "--check rechaza un catálogo ausente" 1 "no es válido" tk catalog --check

# ---------------------------------------------------------------- fechas de agentes
fresh
agent "$AGENTS/uno.md" uno "Contenido nuevo."
check "agente editado sin regenerar: --check falla" 1 "corre 'catalog'" tk catalog --check
check "agente editado sin regenerar: validate falla" 1 "corre 'catalog'" tk validate
tk catalog >/dev/null
check "agente editado: updated pasa a hoy y added se conserva" 0 "| $(day -5) | $HOY |" row uno
KIT="$PWD"
for variante in "commit mañana:1:docs: agente" "commit ayer (otra zona horaria):-1:docs: agente" \
                "[skip-date]:3:docs: agente [skip-date]"; do
  IFS=: read -r etiqueta dias mensaje <<< "$variante"
  rm -rf "$TMP/var"; cp -R "$KIT" "$TMP/var"; cd "$TMP/var" || exit 1
  commit . "$dias" "$mensaje"
  check "agente estable tras $etiqueta" 0 "en sincronía" tk catalog --check
done
when="$(day 9)T12:00:00+0000"
GIT_COMMITTER_DATE="$when" git commit -q --amend --no-edit --date="$when"
check "agente estable tras amend con otra fecha" 0 "en sincronía" tk catalog --check
git reset -q --soft HEAD~1
commit . 20 "squash"
check "agente estable tras squash" 0 "en sincronía" tk catalog --check
git clone -q --depth 1 "file://$PWD" "$TMP/clon" 2>/dev/null
cd "$TMP/clon" || exit 1
git -c protocol.file.allow=always submodule --quiet update --init 2>/dev/null
check "clon superficial: --check" 0 "en sincronía" tk catalog --check

fresh
cp "$AGENTS/uno.md" "$AGENTS/dos.md"
edit "$AGENTS/dos.md" 's/^name: uno/name: dos/'
check "agente nuevo sin registrar" 1 "sin fechas en catalog/agents.yaml" tk catalog --check
tk catalog >/dev/null
commit . 2 "agente parecido a otro"
check "agente nuevo parecido a otro: estable tras el commit" 0 "en sincronía" tk catalog --check
check "agente nuevo: added y updated de hoy, sin heredar historia" 0 "| $HOY | $HOY |" row dos
rm "$AGENTS/dos.md"
check "agente borrado sin regenerar" 1 "ya no existe" tk catalog --check
tk catalog >/dev/null
check "agente borrado y regenerado" 0 "en sincronía" tk catalog --check

fresh
antes="$(row uno)"
printf '\n' >> "$AGENTS/uno.md"
tk catalog --keep-agent-dates >/dev/null
check "--keep-agent-dates conserva la fecha" 0 "$antes" row uno
check "--keep-agent-dates deja el catálogo sincronizado" 0 "en sincronía" tk catalog --check
awk '{printf "%s\r\n", $0}' "$AGENTS/uno.md" > "$TMP/crlf" && cat "$TMP/crlf" > "$AGENTS/uno.md"
check "un checkout CRLF no cambia el hash del agente" 0 "en sincronía" tk catalog --check

registry_case() { # registry_case <descripción> <expresión sed> <mensaje>
  fresh
  edit catalog/agents.yaml "$2"
  before="$(sums)"
  check "agents.yaml: $1 (--check)" 1 "$3" tk catalog --check
  check "agents.yaml: $1 (validate)" 1 "$3" tk validate
}
registry_case "fecha imposible" 's/updated: .*/updated: "2026-02-30"/' "fechas 'YYYY-MM-DD' válidas"
registry_case "fecha sin comillas" 's/updated: .*/updated: 2026-02-10/' "entre comillas"
registry_case "added posterior a updated" "s/updated: .*/updated: \"$(day -900)\"/" "posterior a updated"
registry_case "fecha futura" "s/updated: .*/updated: \"$(day 5)\"/" "en el futuro"
registry_case "YAML roto" 's/^agents:/agents: [/' "YAML inválido"
fresh; printf 'agents: [\n' > catalog/agents.yaml; before="$(sums)"
check "agents.yaml roto: catalog no escribe" 1 "no se escribe" tk catalog
check "agents.yaml roto: archivos intactos" 0 "" unchanged "$before"

# ---------------------------------------------------------------- errores y submódulos
fresh
edit skills/propio/SKILL.md '/origin:/d'
before="$(sums)"
check "catalog no escribe con errores de validación" 1 "falta metadata.origin" tk catalog
check "catalog con errores: archivos intactos" 0 "" unchanged "$before"
edit skills/propio/SKILL.md 's/^description:.*/description: [/'
check "YAML inválido en el frontmatter: error con archivo" 1 "skills/propio/SKILL.md: YAML inválido" tk validate

git clone -q "file://$BASE" "$TMP/sin-sub" 2>/dev/null
cd "$TMP/sin-sub" || exit 1
before="$(sums)"
check "sin submódulos: catalog falla" 1 "external/remoto: submódulo no inicializado" tk catalog
check "sin submódulos: no borra filas" 0 "" unchanged "$before"
check "sin submódulos: --check falla" 1 "no inicializado" tk catalog --check
check "sin submódulos: validate solo avisa" 0 "no inicializado" tk validate

printf '\nMás.\n' >> "$UP/skills/remoto/SKILL.md"
commit "$UP" -10 "v2"
new="$(git -C "$UP" rev-parse --short=7 HEAD)"
fresh
git -C external/remoto -c protocol.file.allow=always fetch -q origin 2>/dev/null
git -C external/remoto checkout -q "$new"
before="$(sums)"
check "submódulo movido sin git add: catalog falla" 1 "git add external/remoto" tk catalog
check "submódulo movido sin git add: archivos intactos" 0 "" unchanged "$before"
git add external/remoto
check "bump de submódulo sin regenerar: --check falla" 1 "desactualizado" tk catalog --check
check "bump de submódulo: validate pide actualizar el catálogo" 0 "actualiza upstream-commit" tk validate
edit catalog/community.yaml "s/$pin/$new/"
tk catalog >/dev/null
check "bump: el catálogo previo al commit usa el commit nuevo" 0 "\`$new\` | $(day -10)" row remoto
commit . 1 "bump"
check "bump: sincronizado tras el commit" 0 "en sincronía" tk catalog --check

# ---------------------------------------------------------------- tipos inesperados
# Cambia cada valor de los YAML por null, número, lista y mapa: puede ser válido o no,
# pero nunca debe terminar en traza.
types_ok() {
  python3 - <<'PY'
import contextlib, copy, functools, io, pathlib, sys
sys.path.insert(0, "scripts")
import toolkit
import yaml

# El historial no cambia durante la prueba: sin esta caché serían miles de procesos git.
for name in ("git", "git_dates"):
    setattr(toolkit, name, functools.lru_cache(None)(getattr(toolkit, name)))

def paths(node, prefix=()):
    items = node.items() if isinstance(node, dict) else enumerate(node) if isinstance(node, list) else ()
    for key, value in items:
        yield prefix + (key,)
        yield from paths(value, prefix + (key,))

def front(path):
    text = path.read_text(encoding="utf-8")
    end = text.find("\n---", 4)
    return yaml.safe_load(text[4:end]), lambda d: "---\n" + yaml.safe_dump(d) + text[end + 1:]

def plain(path):
    return yaml.safe_load(path.read_text(encoding="utf-8")), yaml.safe_dump

files = {"skills/propio/SKILL.md": front, "standalone/suelto/SKILL.md": front,
         "vendor/copia/SKILL.md": front, "vendor/copia/SOURCE.md": front,
         "adapters/claude-code/agents/uno.md": front, "catalog/community.yaml": plain,
         "catalog/frontend-anti-slop.yaml": plain, "catalog/agents.yaml": plain}
bad = total = 0
for name, load in files.items():
    path = pathlib.Path(name)
    original = path.read_bytes()
    data, dump = load(path)
    variants = [([], "raíz")]
    for where in paths(data):
        for value in (None, 7, [], ["x"], {"a": 1}):
            changed = copy.deepcopy(data)
            node = changed
            for key in where[:-1]:
                node = node[key]
            node[where[-1]] = value
            variants.append((changed, f"{where}={value!r}"))
    for changed, label in variants:
        path.write_text(dump(changed), encoding="utf-8")
        for cmd in (["validate"], ["catalog", "--check"]):
            total += 1
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    toolkit.main(cmd)
            except Exception as exc:
                bad += 1
                print(f"{name} {label} {cmd}: {type(exc).__name__}: {exc}")
    path.write_bytes(original)
assert total > 300, total
sys.exit(1 if bad else 0)
PY
}
fresh
check "tipos YAML inesperados no terminan en traza" 0 "" types_ok
fresh; printf 'entries:\n' > catalog/community.yaml
check "community.yaml con entries nulo" 1 "falta la lista 'entries'" tk validate

echo "toolkit_test: ${passed} passed, ${failed} failed"
[ "$failed" -eq 0 ]
