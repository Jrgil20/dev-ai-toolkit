#!/usr/bin/env bash
# Extrae el bloque bash de skills/clean-architecture/references/dependency-rules.md y lo ejecuta sobre
# imports prohibidos y permitidos, uno por carpeta. Si el documento cambia, se prueba lo que diga el documento.
# Uso: bash tests/clean_architecture_patterns_test.sh [DOCUMENTO.md]
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOC="${1:-$ROOT/skills/clean-architecture/references/dependency-rules.md}"
WORK="$(mktemp -d)"; trap 'chmod -R u+rwx "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT

passed=0; failed=0
ok() { local desc="$1"; shift; if "$@"; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: $desc"; fi; }

awk '/^```bash$/ { on=1; next } /^```$/ { on=0 } on' "$DOC" > "$WORK/cmd.sh"
[[ -s "$WORK/cmd.sh" ]] || { echo "FAIL: $DOC no contiene ningún bloque bash"; exit 1; }
bash -n "$WORK/cmd.sh" || { echo "FAIL: el bloque no es bash válido"; exit 1; }

new() { rm -rf "$WORK/p"; mkdir -p "$WORK/p/src/domain" "$WORK/p/src/application"; echo 'x = 1' > "$WORK/p/src/domain/base.py"; echo 'x = 1' > "$WORK/p/src/application/base.py"; }
run() { OUT="$(cd "$WORK/p" && bash "$WORK/cmd.sh" 2>&1)"; RC=$?; }
# hit CAPA EXT LÍNEA: el archivo aparece en la salida. miss: no aparece y nada más falla.
hit()  { new; printf '%s\n' "$3" > "$WORK/p/src/$1/caso.$2"; run; ok "$1 debe detectar: $3" grep -q 'caso\.' <<<"$OUT"; ok "$1 no puede dar por limpio: $3" test "$RC" -ne 0; }
miss() { new; printf '%s\n' "$3" > "$WORK/p/src/$1/caso.$2"; run; ok "$1 debe permitir: $3 [$OUT]" test "$RC" -eq 0; }

both_bad_py=(
  'from infrastructure.db import Db' 'from infrastructure import db' 'import infrastructure' 'import infrastructure.db as db'
  'import os, infrastructure.db' 'from app.infrastructure.db import Db' 'from ..infrastructure.db import Db' 'from ...infra import db'
  'from .. import infrastructure' 'from app import infrastructure' 'from app import (config, infra)' 'from src.adapters import Repo'
  '    from infrastructure.db import Db' 'if DEBUG: import infrastructure' 'x = 1; from infra import db'
  'from infrastructure.domain.models import M' 'from app.infrastructure.domain import M' 'import app.domain.infra, infrastructure.db'
  'from sqlalchemy.orm import Session' 'import sqlalchemy as sa' 'import boto3' 'import os, requests' 'from prisma import Client' 'from django.db import models'
)
both_bad_ts=(
  'import { X } from "../infrastructure/x"' "import { X } from '../../infra/x'" 'import { X } from "@/infrastructure/x"' 'import { X } from "infrastructure/x"'
  'import { X } from "src/infrastructure/x"' 'import { X } from "~/ui/x"' 'import "../infrastructure/x"' 'const x = require("../infrastructure/x")'
  "const x = await import('../infrastructure/x')" 'export * from "../adapters"' "} from '../infrastructure'" "import x from'../infra'" "import { db } from '..'" 'import { db } from "../.."'
  "import x from '../infra.js'" 'import(`../infra/x`)' "import a from './a'; import b from '../infra/b'" 'import { PrismaClient } from "@prisma/client"' 'import express from "express"'
)
for l in domain application; do
  for s in "${both_bad_py[@]}"; do hit "$l" py "$s"; done
  for s in "${both_bad_ts[@]}"; do hit "$l" ts "$s"; done
done
for s in 'from application.use_cases import Pay' 'from application import use_cases' 'from app.application.ports import P'; do hit domain py "$s"; miss application py "$s"; done
hit domain ts 'import { Pay } from "../application/pay"'
hit domain tsx "import x from '../infra/x'"; hit domain mjs "import x from '../infra/x'"

good_py=(
  '# from infrastructure.db import Db' '    # import boto3' 'x = 1  # from infrastructure import db' 'from app.domain.infra import X' 'import app.domain.infra as i' 'from domain.infra.x import X' 'from app.domain import infra'
  'from domain.order import Order' 'from app.domain.ui_rules import X' 'from domain.adapters_policy import X' 'from infrastructure_policy import X' 'from my_infrastructure import X'
  'import requests_mock' 'from .requests import Request' 'from uikit import X' 'infrastructure = 1' 'from .order import infra_cost'
)
good_ts=(
  "// import x from '../infrastructure/x'" "/* import x from '../infra/x' */" " * import x from '../infra/x'" "const a = 1; // from '../infra/x'" 'import { X } from "./order"' 'import { b } from "./uikit"' 'import { b } from "../ui-rules/x"'
  'import { b } from "../domain/infra/x"' "import ui from './order'" "const l = Array.from('infra')" 'import x from "express-like"' "import x from '../orders'"
)
for l in domain application; do
  for s in "${good_py[@]}"; do miss "$l" py "$s"; done
  for s in "${good_ts[@]}"; do miss "$l" ts "$s"; done
done
miss domain md 'from infrastructure import db'
miss application ts 'import { O } from "../domain/order"'

# Lo que no se puede revisar no está limpio.
new; run; ok "un proyecto sin violaciones sale con 0" test "$RC" -eq 0
new; rm -rf "$WORK/p/src/domain"; run; ok "falta una carpeta: no es limpio" test "$RC" -gt 1
new; rm "$WORK/p/src/application/base.py"; run; ok "0 archivos revisados: no es limpio" test "$RC" -gt 1
new; echo 'import boto3' > "$WORK/p/src/domain/a.py"; rm -rf "$WORK/p/src/application"; run; ok "violación y revisión incompleta: gana la incompleta" test "$RC" -gt 1
new; mkdir "$WORK/stub"; printf '#!/usr/bin/env bash\necho "grep: fallo" >&2\nexit 2\n' > "$WORK/stub/grep"; chmod +x "$WORK/stub/grep"
OUT="$(cd "$WORK/p" && PATH="$WORK/stub:$PATH" bash "$WORK/cmd.sh" 2>&1)"; RC=$?; ok "grep con rc 2: no es limpio" test "$RC" -gt 1
new; mkdir "$WORK/p/src/domain/a b"; echo 'import boto3' > "$WORK/p/src/domain/a b/caso.py"; run; ok "rutas con espacios" grep -q 'a b/caso.py' <<<"$OUT"
new; printf 'x = "\xf1\x00"\nfrom infrastructure import db\n' > "$WORK/p/src/domain/caso.py"; run; ok "archivo con bytes raros" grep -q 'caso.py:2' <<<"$OUT"
new; printf 'from infrastructure import db\r\n' > "$WORK/p/src/domain/caso.py"; run; ok "finales de línea CRLF" test "$RC" -eq 1

echo "$passed passed, $failed failed"
(( failed == 0 ))
