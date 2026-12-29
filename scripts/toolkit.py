#!/usr/bin/env python3
"""Herramienta de mantenimiento de dev-ai-toolkit.

Subcomandos:
  validate   Valida frontmatter (spec agentskills.io), fechas de metadata,
             archivos referenciados, SOURCE.md de vendor/, submódulos de external/
             y el catálogo de comunidad. Reporta lo vencido y lo que vence pronto.
  catalog    Genera CATALOG.md con fechas y estado de vigencia de todo el kit, y pone
             al día catalog/agents.yaml (fechas y hash de cada subagente). Exige los
             submódulos inicializados: sin ellos el catálogo saldría incompleto.
  external   Compara cada submódulo de external/ y cada recurso de
             catalog/frontend-anti-slop.yaml con su upstream (requiere red) y dice
             si está al día o cuántos commits va atrasado. Nunca clona nada.

Uso:
  python3 scripts/toolkit.py validate [--fail-on-stale] [--today YYYY-MM-DD]
  python3 scripts/toolkit.py catalog  [--today YYYY-MM-DD] [--check | --keep-agent-dates]
  python3 scripts/toolkit.py external [--fail-if-behind]

Requiere: Python 3.9+, PyYAML (pip install pyyaml) y git (submódulos e historial).
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    sys.exit("Falta PyYAML: pip install pyyaml")

ROOT = Path(__file__).resolve().parent.parent
NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
SHA_RE = re.compile(r"[0-9a-f]{7,40}")   # commit abreviado o completo
# Ventana de revisión (meses) según qué tan rápido envejece el contenido.
VOLATILITY_MONTHS = {"conceptual": 12, "tooling": 6, "pricing": 3}
STATUSES = {"active", "incomplete", "deprecated"}
LANGS = {"es", "en"}
OWN_META_KEYS = ["added", "updated", "review-by", "volatility", "status", "lang", "origin"]
SOURCE_KEYS = ["upstream-repo", "upstream-path", "upstream-commit", "upstream-commit-date",
               "license", "synced", "review-by", "modified"]
COMMUNITY_KEYS = ["id", "repo", "kind", "license", "upstream-commit", "upstream-commit-date",
                  "verified", "review-by", "vendored", "recommended", "install"]
# Registro de recursos externos anti-slop de frontend/UI (solo metadata, sin instalar).
FRONTEND_KEYS = ["id", "name", "repo", "layer", "kind", "license", "upstream-commit",
                 "upstream-commit-date", "verified", "review-by", "purpose", "install",
                 "dependencies", "when", "incompatible-with"]
FRONTEND_RULE_IDS = ("lazy-install", "context-isolation", "priority-order")
FRONTEND_KINDS = {"reference", "skill", "toolkit", "rubric", "engine"}
FRONTEND_MONTHS = 3
SOON_DAYS = 30
SKIP_DATE_TAG = "[skip-date]"
AGENT_MONTHS = 6
AGENT_KEYS = ("added", "updated", "sha256")
AGENTS_HEADER = """\
# Fechas de los subagentes de adapters/claude-code/agents/ (su formato no admite metadata).
#
# Lo escribe `python3 scripts/toolkit.py catalog`: si el contenido de un agente cambió
# (sha256 distinto), pone `updated` en la fecha de hoy. Con `--keep-agent-dates` solo
# renueva el hash (cambios de formato). Al vivir aquí y no en el historial git, las fechas
# no dependen del día del commit, de [skip-date], ni de un squash, rebase o clon superficial.
"""
HEADER_RE = re.compile(
    r"^> Generado por `python3 scripts/toolkit\.py catalog` el \*\*([^*\n]*)\*\*", re.MULTILINE)
# Rutas relativas mencionadas en un SKILL.md (references/x.md, scripts/y.py, assets/z).
REF_RE = re.compile(r"(?<![\w/.-])((?:references|scripts|assets)/[\w./-]+\.[A-Za-z0-9]+)")


# --------------------------------------------------------------------------- utilidades
def parse_date(value: str) -> dt.date:
    return dt.date.fromisoformat(value)


def is_date(value) -> bool:
    """True si `value` es un string 'YYYY-MM-DD' que además es una fecha real."""
    if not isinstance(value, str) or not DATE_RE.fullmatch(value):
        return False
    try:
        parse_date(value)
    except ValueError:
        return False
    return True


def add_months(d: dt.date, months: int) -> dt.date:
    y, m = divmod(d.month - 1 + months, 12)
    year, month = d.year + y, m + 1
    for day in (d.day, 30, 29, 28):
        try:
            return dt.date(year, month, day)
        except ValueError:
            continue
    raise ValueError(d)


def read_frontmatter(path: Path) -> tuple[dict, str]:
    text = path.read_text(encoding="utf-8")
    if not text.startswith("---\n"):
        raise ValueError("no empieza con frontmatter '---'")
    end = text.find("\n---", 4)
    if end == -1:
        raise ValueError("frontmatter sin cierre '---'")
    try:
        data = yaml.safe_load(text[4:end]) or {}
    except yaml.YAMLError as exc:
        raise ValueError(f"YAML inválido en el frontmatter: {exc}") from exc
    if not isinstance(data, dict):
        raise ValueError("frontmatter no es un mapa YAML")
    return data, text[end + 4:]


def git_dates(path: Path) -> tuple[str | None, str | None]:
    """(primer commit, último commit) que tocan `path`, o (None, None) sin historial.

    Ignora commits cuyo mensaje contiene SKIP_DATE_TAG (movimientos, cambios solo de
    metadata, formato): no cambian el contenido, así que no cuentan como "actualizado".
    Solo sirve para avisos de `validate`: CATALOG.md no puede depender de estas fechas,
    porque cambian con el día del commit, un squash o un rebase.
    """
    rel = str(path.relative_to(ROOT))
    try:
        out = subprocess.run(
            ["git", "log", "--follow", "--format=%cs", "--invert-grep", "--fixed-strings",
             f"--grep={SKIP_DATE_TAG}", "--", rel],
            cwd=ROOT, capture_output=True, text=True, check=True,
        ).stdout.split()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None, None
    return (out[-1], out[0]) if out else (None, None)


def git(*args: str, cwd: Path = ROOT) -> str | None:
    try:
        return subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True,
                              check=True).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def submodules() -> list[dict]:
    """Submódulos declarados en .gitmodules: path, url, branch y commit fijado (gitlink)."""
    if not (ROOT / ".gitmodules").exists():
        return []
    raw = git("config", "-f", ".gitmodules", "--get-regexp",
              r"^submodule\..*\.(path|url|branch|toolkit-skills)$")
    mods: dict[str, dict] = {}
    for line in (raw or "").splitlines():
        key, value = line.split(" ", 1)
        name, field_ = key[len("submodule."):].rsplit(".", 1)
        mods.setdefault(name, {})[field_] = value
    out = []
    for name, m in sorted(mods.items()):
        path = m.get("path", name)
        # El índice, no HEAD: es lo que tendrá el próximo commit, así que el catálogo
        # generado antes de commitear un bump coincide con el que verá CI después.
        pinned = None
        staged = git("ls-files", "-s", "--", path)   # "160000 <sha> 0\t<path>"
        if staged and staged.startswith("160000"):
            pinned = staged.split()[1]
        # toolkit-skills = "<carpeta>:<stack> ..." (sin la clave: todos, stack general)
        declared = [tuple(pair.split(":", 1)) if ":" in pair else (pair, "general")
                    for pair in m.get("toolkit-skills", "").split()]
        out.append({"name": name, "path": path, "url": m.get("url", ""), "skills": declared,
                    "branch": m.get("branch", ""), "pinned": pinned,
                    "initialized": (ROOT / path / ".git").exists()})
    return out


def submodule_problems() -> list[str]:
    """Motivos por los que external/ no permite generar ni comprobar el catálogo."""
    problems = []
    for sm in submodules():
        if not sm["initialized"]:
            problems.append(f"{sm['path']}: submódulo no inicializado "
                            "(git submodule update --init)")
            continue
        head = git("rev-parse", "HEAD", cwd=ROOT / sm["path"])
        if not sm["pinned"] or head != sm["pinned"]:
            problems.append(
                f"{sm['path']}: la copia está en {(head or '?')[:7]} pero el commit fijado es "
                f"{(sm['pinned'] or 'ninguno')[:7]} (si es un bump: git add {sm['path']}; "
                "si no: git submodule update)")
    return problems


# --------------------------------------------------------------------------- fechas de agentes
def agent_files() -> list[Path]:
    return sorted((ROOT / "adapters" / "claude-code" / "agents").glob("*.md"))


def agent_hash(path: Path) -> str:
    """sha256 del contenido con saltos LF, para que un checkout CRLF no lo altere."""
    return hashlib.sha256(path.read_bytes().replace(b"\r\n", b"\n")).hexdigest()


def read_agent_dates() -> dict[str, dict]:
    """catalog/agents.yaml como {agente: {added, updated, sha256}}. ValueError si es inválido."""
    path = ROOT / "catalog" / "agents.yaml"
    if not path.exists():
        return {}
    try:
        data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    except (yaml.YAMLError, UnicodeDecodeError) as exc:
        raise ValueError(f"YAML inválido: {exc}") from exc
    agents = data.get("agents") if isinstance(data, dict) else None
    if not isinstance(agents, dict):
        raise ValueError("falta el mapa 'agents'")
    for name in agents:
        if not isinstance(name, str):
            raise ValueError(f"la clave {name!r} debe ser texto (el nombre del agente, entre comillas)")
    for name, rec in agents.items():
        if not isinstance(rec, dict) or not all(isinstance(rec.get(k), str) for k in AGENT_KEYS):
            raise ValueError(f"{name}: se esperan {', '.join(AGENT_KEYS)} entre comillas")
        if not is_date(rec["added"]) or not is_date(rec["updated"]):
            raise ValueError(f"{name}: added y updated deben ser fechas 'YYYY-MM-DD' válidas")
        if rec["added"] > rec["updated"]:
            raise ValueError(f"{name}: added es posterior a updated")
    return agents


def refresh_agent_dates(records: dict[str, dict], today: dt.date,
                        keep_dates: bool = False) -> dict[str, dict]:
    """Registro al día: conserva fechas si el contenido no cambió; retira agentes borrados."""
    fresh = {}
    for agent in agent_files():
        digest, old = agent_hash(agent), records.get(agent.stem)
        if old is None:
            fresh[agent.stem] = {"added": today.isoformat(), "updated": today.isoformat(),
                                 "sha256": digest}
        elif old["sha256"] == digest or keep_dates:
            fresh[agent.stem] = {**old, "sha256": digest}
        else:
            fresh[agent.stem] = {"added": min(old["added"], today.isoformat()),
                                 "updated": today.isoformat(), "sha256": digest}
    return fresh


def render_agent_dates(records: dict[str, dict]) -> str:
    out = [AGENTS_HEADER.rstrip("\n"), "agents:" if records else "agents: {}"]
    for name, rec in sorted(records.items()):
        out.append(f"  {name}:")
        out += [f'    {key}: "{rec[key]}"' for key in AGENT_KEYS]
    return "\n".join(out) + "\n"


def freshness(review_by: str, today: dt.date, status: str = "active",
              relative: bool = True) -> str:
    """Estado de vigencia. `relative=False` omite los días: CATALOG.md debe ser
    determinista entre días y zonas horarias para que `catalog --check` no falle."""
    if status == "deprecated":
        return "🗄️ obsoleto"
    if status == "incomplete":
        return "🚧 incompleto"
    days = (parse_date(review_by) - today).days
    if days < 0:
        return f"⛔ vencido ({-days} d)" if relative else "⛔ vencido"
    if days <= SOON_DAYS:
        return f"⚠️ vence en {days} d" if relative else "⚠️ por vencer"
    return "✅ vigente"


# --------------------------------------------------------------------------- modelo
@dataclass
class Item:
    kind: str            # own | standalone | vendor | community | agent
    name: str
    path: str
    added: str = ""
    updated: str = ""
    review_by: str = ""
    status: str = "active"
    volatility: str = ""
    lang: str = ""
    origin: str = ""
    license: str = ""
    extra: dict = field(default_factory=dict)


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    stale: list[str] = field(default_factory=list)
    soon: list[str] = field(default_factory=list)

    def err(self, where: str, msg: str):
        self.errors.append(f"{where}: {msg}")

    def warn(self, where: str, msg: str):
        self.warnings.append(f"{where}: {msg}")


# --------------------------------------------------------------------------- validaciones
def check_spec(skill_dir: Path, fm: dict, rep: Report, where: str, upstream: bool = False):
    """upstream=True: contenido de terceros que no controlamos; desajustes menores = aviso."""
    name = fm.get("name")
    if not isinstance(name, str) or not NAME_RE.fullmatch(name) or len(name) > 64:
        rep.err(where, f"name inválido: {name!r}")
    elif name != skill_dir.name:
        (rep.warn if upstream else rep.err)(
            where, f"name '{name}' no coincide con la carpeta '{skill_dir.name}'"
            + (" (upstream; se instala como '" + name + "')" if upstream else ""))
    desc = fm.get("description")
    if not isinstance(desc, str) or not desc.strip():
        rep.err(where, "description vacía o ausente")
    elif len(desc) > 1024:
        rep.err(where, f"description excede 1024 caracteres ({len(desc)})")
    comp = fm.get("compatibility")
    if comp is not None and (not isinstance(comp, str) or len(comp) > 500):
        rep.err(where, "compatibility debe ser texto de ≤500 caracteres")
    meta = fm.get("metadata")
    if meta is not None and (not isinstance(meta, dict)
                             or not all(isinstance(v, str) for v in meta.values())):
        rep.err(where, "metadata debe ser un mapa de strings (citar las fechas)")


def check_body(skill_dir: Path, body: str, rep: Report, where: str):
    lines = body.count("\n")
    if lines > 500:
        rep.warn(where, f"SKILL.md tiene {lines} líneas (>500 recomendado por el spec)")
    missing = sorted({r for r in REF_RE.findall(body) if not (skill_dir / r).exists()})
    for ref in missing:
        rep.warn(where, f"referencia a archivo inexistente: {ref}")


def check_dates(meta: dict, rep: Report, where: str, today: dt.date) -> bool:
    ok = True
    for key in ("added", "updated", "review-by"):
        if not is_date(meta.get(key)):
            rep.err(where, f"metadata.{key} debe ser una fecha 'YYYY-MM-DD' válida entre comillas")
            ok = False
    if not ok:
        return False
    added, updated, review = (parse_date(meta[k]) for k in ("added", "updated", "review-by"))
    if added > updated:
        rep.err(where, "added es posterior a updated")
    if updated > today:
        rep.err(where, "updated está en el futuro")
    if review <= updated:
        rep.err(where, "review-by debe ser posterior a updated")
    months = VOLATILITY_MONTHS.get(meta.get("volatility", ""))
    if months and review > add_months(updated, months):
        rep.warn(where, f"review-by excede la ventana de {months} meses para "
                        f"volatility={meta['volatility']}")
    return True


def load_own(base: str, kind: str, rep: Report, today: dt.date) -> list[Item]:
    items = []
    for skill_md in sorted((ROOT / base).glob("*/SKILL.md")):
        sdir = skill_md.parent
        where = str(skill_md.relative_to(ROOT))
        try:
            fm, body = read_frontmatter(skill_md)
        except ValueError as exc:
            rep.err(where, str(exc))
            continue
        check_spec(sdir, fm, rep, where)
        check_body(sdir, body, rep, where)
        meta = fm.get("metadata") or {}
        if not isinstance(meta, dict) or not all(isinstance(v, str) for v in meta.values()):
            continue                        # check_spec ya reportó el error
        for key in OWN_META_KEYS:
            if key not in meta:
                rep.err(where, f"falta metadata.{key}")
        if meta.get("status") not in STATUSES:
            rep.err(where, f"metadata.status debe ser uno de {sorted(STATUSES)}")
        if meta.get("volatility") not in VOLATILITY_MONTHS:
            rep.err(where, f"metadata.volatility debe ser uno de {sorted(VOLATILITY_MONTHS)}")
        if meta.get("lang") not in LANGS:
            rep.err(where, f"metadata.lang debe ser uno de {sorted(LANGS)}")
        if not check_dates(meta, rep, where, today):
            continue
        _, last_commit = git_dates(sdir)
        if last_commit and last_commit > meta["updated"]:
            rep.warn(where, f"último commit ({last_commit}) es posterior a metadata.updated "
                            f"({meta['updated']}): ¿olvidaste actualizar la fecha?")
        item = Item(kind, fm.get("name", sdir.name), str(sdir.relative_to(ROOT)),
                    meta["added"], meta["updated"], meta["review-by"],
                    meta.get("status", ""), meta.get("volatility", ""),
                    meta.get("lang", ""), meta.get("origin", ""), fm.get("license", ""))
        items.append(item)
    return items


def load_vendor(rep: Report, today: dt.date) -> list[Item]:
    items = []
    for skill_md in sorted((ROOT / "vendor").glob("*/SKILL.md")):
        sdir = skill_md.parent
        where = str(sdir.relative_to(ROOT))
        try:
            fm, body = read_frontmatter(skill_md)
        except ValueError as exc:
            rep.err(where, f"SKILL.md: {exc}")
            continue
        check_spec(sdir, fm, rep, where)
        check_body(sdir, body, rep, where)
        n_errors = len(rep.errors)
        source = sdir / "SOURCE.md"
        if not source.exists():
            rep.err(where, "falta SOURCE.md (origen, commit y licencia)")
            continue
        try:
            src, _ = read_frontmatter(source)
        except ValueError as exc:
            rep.err(where, f"SOURCE.md: {exc}")
            continue
        for key in SOURCE_KEYS:
            if key not in src:
                rep.err(where, f"SOURCE.md sin '{key}'")
            elif not isinstance(src[key], str):
                rep.err(where, f"SOURCE.md: {key} debe ser texto entre comillas")
        if not any(sdir.glob("LICENSE*")) and "sin archivo" not in str(src.get("license", "")) \
                and "no incluye" not in str(src.get("license", "")):
            rep.warn(where, "no hay archivo LICENSE* junto a la copia")
        for key in ("synced", "review-by", "upstream-commit-date"):
            if not is_date(str(src.get(key, ""))):
                rep.err(where, f"SOURCE.md: {key} debe ser una fecha 'YYYY-MM-DD' válida")
        if len(rep.errors) > n_errors:
            continue
        items.append(Item("vendor", fm.get("name", sdir.name), where,
                          added=src["synced"], updated=src["upstream-commit-date"],
                          review_by=src["review-by"], origin=src["upstream-repo"],
                          license=src["license"],
                          extra={"commit": str(src["upstream-commit"])[:7]}))
    return items


def load_community(rep: Report, vendor_names: set[str]) -> tuple[list[Item], dict[str, dict]]:
    path = ROOT / "catalog" / "community.yaml"
    where = "catalog/community.yaml"
    if not path.exists():
        rep.err(where, "no existe")
        return [], {}
    try:
        data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    except yaml.YAMLError as exc:
        rep.err(where, f"YAML inválido: {exc}")
        return [], {}
    raw = data.get("entries") if isinstance(data, dict) else None
    if not isinstance(raw, list):
        rep.err(where, "falta la lista 'entries'")
        return [], {}
    items, seen, entries = [], set(), {}
    for entry in raw:
        if not isinstance(entry, dict) or not isinstance(entry.get("id"), str):
            rep.err(where, "cada entrada debe ser un mapa con 'id' de texto")
            continue
        eid = entry["id"]
        vendored, recommended = entry.get("vendored") or [], entry.get("recommended") or []
        if not isinstance(vendored, list) or not all(isinstance(v, str) for v in vendored):
            rep.err(f"{where}#{eid}", "vendored debe ser una lista de nombres")
            continue
        if not isinstance(recommended, list) or not all(
                isinstance(r, dict) and isinstance(r.get("name"), str) for r in recommended):
            rep.err(f"{where}#{eid}", "recommended debe ser una lista de mapas con 'name'")
            continue
        if not isinstance(entry.get("submodule", ""), str):
            rep.err(f"{where}#{eid}", "submodule debe ser una ruta de texto")
            continue
        entries[eid] = entry
        w = f"{where}#{eid}"
        for key in COMMUNITY_KEYS:
            if key not in entry:
                rep.err(w, f"falta '{key}'")
        if eid in seen:
            rep.err(w, "id duplicado")
        seen.add(eid)
        dates_ok = True
        for key in ("verified", "review-by", "upstream-commit-date"):
            if not is_date(entry.get(key)):
                rep.err(w, f"{key} debe ser una fecha 'YYYY-MM-DD' válida entre comillas")
                dates_ok = False
        for v in entry.get("vendored") or []:
            if v not in vendor_names:
                rep.err(w, f"declara vendored '{v}' pero no existe vendor/{v}/")
        sub = entry.get("submodule")
        if sub and sub not in {s["path"] for s in submodules()}:
            rep.err(w, f"declara submodule '{sub}' pero no está en .gitmodules")
        if dates_ok:
            items.append(Item("community", eid, entry.get("repo", ""),
                              updated=str(entry.get("upstream-commit-date", "")),
                              review_by=entry["review-by"], license=entry.get("license", ""),
                              extra={"verified": entry.get("verified", ""),
                                     "commit": entry.get("upstream-commit", ""),
                                     "version": entry.get("upstream-version", "n/a"),
                                     "vendored": entry.get("vendored") or [],
                                     "submodule": entry.get("submodule", ""),
                                     "recommended": [r.get("name") for r in
                                                     entry.get("recommended") or []]}))
    return items, entries


def load_frontend(rep: Report, today: dt.date) -> tuple[list[Item], dict]:
    """Recursos externos anti-slop de frontend/UI: solo metadata, nunca instalación.

    Devuelve las entradas como `Item` (para vencimientos y conteos) y el documento
    completo (reglas, capas, routing) para renderizarlo en CATALOG.md.
    """
    path = ROOT / "catalog" / "frontend-anti-slop.yaml"
    where = "catalog/frontend-anti-slop.yaml"
    data: dict = {}
    if not path.exists():
        rep.err(where, "no existe")
        return [], data
    try:
        loaded = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    except yaml.YAMLError as exc:
        rep.err(where, f"YAML inválido: {exc}")
        return [], {}
    if not isinstance(loaded, dict):
        rep.err(where, "el documento debe ser un mapa YAML")
        return [], {}
    data = loaded

    rules = data.get("rules")
    if not isinstance(rules, list) or not rules:
        rep.err(where, "falta la lista 'rules' con las reglas operativas")
        rules = []
    rule_ids = []
    for rule in rules:
        if not isinstance(rule, dict):
            rep.err(where, "cada regla debe ser un mapa")
            continue
        rid = str(rule.get("id", "?"))
        rule_ids.append(rid)
        for key in ("id", "label", "text"):
            if not isinstance(rule.get(key), str) or not rule[key].strip():
                rep.err(f"{where}#rule:{rid}", f"falta '{key}'")
    for required in FRONTEND_RULE_IDS:
        if required not in rule_ids:
            rep.err(where, f"falta la regla operativa '{required}'")
    for dup in sorted({rid for rid in rule_ids if rule_ids.count(rid) > 1}):
        rep.err(where, f"id de regla duplicado: {dup}")

    layers = data.get("layers")
    if not isinstance(layers, list) or not layers:
        rep.err(where, "falta la lista 'layers'")
        layers = []
    layer_ids = []
    for layer in layers:
        if not isinstance(layer, dict):
            rep.err(where, "cada capa debe ser un mapa")
            continue
        layer_ids.append(layer.get("id", "?"))
        for key in ("id", "title"):
            if not isinstance(layer.get(key), str) or not layer[key].strip():
                rep.err(f"{where}#layer:{layer.get('id', '?')}", f"falta '{key}'")

    routing = data.get("routing")
    if not isinstance(routing, dict):
        rep.err(where, "falta el mapa 'routing' con la matriz de exclusión mutua")
        routing = {}
    for key in ("never-combine", "allowed"):
        block = routing.get(key)
        if not isinstance(block, dict):
            rep.err(where, f"routing.{key} debe ser un mapa con heading e items")
            continue
        if not isinstance(block.get("heading"), str) or not block["heading"].strip():
            rep.err(where, f"routing.{key} sin 'heading'")
        items = block.get("items")
        if not isinstance(items, list) or not items or not all(
                isinstance(i, str) and i.strip() for i in items):
            rep.err(where, f"routing.{key} debe tener 'items' no vacíos")

    entries = data.get("entries")
    if not isinstance(entries, list) or not entries:
        rep.err(where, "falta la lista 'entries'")
        entries = []
    items, seen = [], set()
    for entry in entries:
        if not isinstance(entry, dict):
            rep.err(where, "cada entrada debe ser un mapa")
            continue
        eid = str(entry.get("id", "?"))
        w = f"{where}#{eid}"
        for key in FRONTEND_KEYS:
            if key not in entry:
                rep.err(w, f"falta '{key}'")
        if eid in seen:
            rep.err(w, "id duplicado")
        seen.add(eid)
        if entry.get("layer") not in layer_ids:
            rep.err(w, f"layer inválido: {entry.get('layer')!r}")
        if entry.get("kind") not in sorted(FRONTEND_KINDS):
            rep.err(w, f"kind inválido: {entry.get('kind')!r}")
        for key in ("name", "repo", "license", "purpose", "when"):
            if not isinstance(entry.get(key), str) or not entry[key].strip():
                rep.err(w, f"'{key}' debe ser texto no vacío")
        if "path" in entry and (not isinstance(entry["path"], str)
                                or not entry["path"].strip()):
            rep.err(w, "'path' debe ser texto no vacío si se declara")
        install = entry.get("install")
        if not isinstance(install, dict) or not install or not all(
                isinstance(v, str) and v.strip() for v in install.values()):
            rep.err(w, "install debe ser un mapa no vacío de comandos o instrucciones")
        deps = entry.get("dependencies")
        if not isinstance(deps, list) or not deps or not all(
                isinstance(d, str) and d.strip() for d in deps):
            rep.err(w, "dependencies debe ser una lista no vacía de strings")
        inc = entry.get("incompatible-with")
        if not isinstance(inc, list) or not inc or not all(
                isinstance(d, str) and d.strip() for d in inc):
            rep.err(w, "incompatible-with debe ser una lista no vacía de strings")
        if "upstream-version" in entry and not isinstance(entry["upstream-version"], str):
            rep.err(w, "'upstream-version' debe ser texto si se declara")

        dates_ok = True
        for key in ("verified", "review-by", "upstream-commit-date"):
            if not is_date(entry.get(key)):
                rep.err(w, f"{key} debe ser una fecha 'YYYY-MM-DD' válida entre comillas")
                dates_ok = False
        if dates_ok:
            verified = parse_date(entry["verified"])
            review = parse_date(entry["review-by"])
            commit_date = parse_date(entry["upstream-commit-date"])
            if verified > today:
                rep.err(w, "verified está en el futuro")
            if review <= verified:
                rep.err(w, "review-by debe ser posterior a verified")
            if review > add_months(verified, FRONTEND_MONTHS):
                rep.warn(w, f"review-by excede la ventana de {FRONTEND_MONTHS} meses "
                            "para recursos externos")
            if commit_date > verified:
                rep.warn(w, "upstream-commit-date es posterior a verified: re-verificar")
            items.append(Item("frontend", entry.get("name", eid),
                              f"https://github.com/{entry.get('repo', '')}",
                              updated=entry["upstream-commit-date"],
                              review_by=entry["review-by"],
                              license=entry.get("license", ""),
                              extra={"id": eid,
                                     "commit": str(entry.get("upstream-commit", "")),
                                     "version": entry.get("upstream-version", "n/a"),
                                     "layer": entry.get("layer", ""),
                                     "kind": entry.get("kind", "")}))
    return items, data


def load_external(rep: Report, community: dict[str, dict]) -> list[Item]:
    """Skills que llegan por submódulo git (external/). Las fechas de revisión salen de
    la entrada de catalog/community.yaml que declara `submodule: <path>`."""
    by_path = {e.get("submodule"): e for e in community.values() if e.get("submodule")}
    items = []
    for sm in submodules():
        where = sm["path"]
        entry = by_path.get(where)
        if entry is None:
            rep.err(where, "submódulo sin entrada en catalog/community.yaml (campo submodule)")
            continue
        if not is_date(entry.get("review-by")):     # load_community ya reportó el error
            continue
        if not sm["branch"]:
            rep.warn(where, "sin 'branch' en .gitmodules: `git submodule update --remote` "
                            "no sabrá qué rama seguir")
        commit, date = entry.get("upstream-commit"), entry.get("upstream-commit-date")
        commit_date = (git("log", "-1", "--format=%cs", sm["pinned"] or "HEAD",
                           cwd=ROOT / where) or "") if sm["initialized"] else ""
        if not isinstance(commit, str) or not SHA_RE.fullmatch(commit):
            rep.err(where, f"upstream-commit ({commit!r}) debe ser texto de 7 a 40 caracteres "
                           f"hexadecimales; el submódulo apunta a {(sm['pinned'] or '?')[:7]}")
        elif sm["pinned"] and not sm["pinned"].startswith(commit):
            rep.err(where, f"el submódulo apunta a {sm['pinned'][:len(commit)]} pero el catálogo "
                           f"dice {commit!r}: revisa el cambio y actualiza "
                           "upstream-commit, upstream-commit-date, verified y review-by")
        # Una fecha inválida ya la reportó load_community.
        if sm["pinned"] and commit_date and is_date(date) and date != commit_date:
            rep.err(where, f"el commit fijado es del {commit_date} pero el catálogo dice {date}: "
                           "actualiza upstream-commit-date, verified y review-by")
        if not sm["initialized"]:
            rep.warn(where, "submódulo no inicializado: git submodule update --init")
            skill_dirs = []
        elif sm["skills"]:
            skill_dirs = []
            for folder, stack in sm["skills"]:
                sdir = ROOT / where / "skills" / folder
                if (sdir / "SKILL.md").exists():
                    skill_dirs.append((sdir, stack))
                else:
                    rep.err(where, f"toolkit-skills declara '{folder}' pero no existe "
                                   f"skills/{folder}/SKILL.md (¿upstream lo renombró?)")
        else:
            found = sorted(p.parent for p in (ROOT / where).glob("skills/*/SKILL.md")) \
                or sorted(p.parent for p in (ROOT / where).glob("SKILL.md"))
            skill_dirs = [(d, "general") for d in found]
            if not skill_dirs:
                rep.err(where, "el submódulo no contiene ningún SKILL.md")
        stacks = sorted({s for _, s in sm["skills"]} - {"general"})
        if stacks and entry.get("stack") != ", ".join(stacks):
            rep.warn(f"catalog/community.yaml#{entry.get('id')}",
                     f"campo stack debería ser '{', '.join(stacks)}' (según .gitmodules)")
        for sdir, stack in skill_dirs:
            w = str(sdir.relative_to(ROOT))
            try:
                fm, body = read_frontmatter(sdir / "SKILL.md")
            except ValueError as exc:
                rep.err(w, str(exc))
                continue
            check_spec(sdir, fm, rep, w, upstream=True)
            check_body(sdir, body, rep, w)
            items.append(Item("external", fm.get("name", sdir.name), w,
                              updated=commit_date, review_by=entry["review-by"],
                              origin=f"https://github.com/{entry.get('repo', '')}",
                              license=entry.get("license", ""),
                              extra={"commit": (sm["pinned"] or "")[:7], "branch": sm["branch"],
                                     "stack": stack,
                                     "verified": entry.get("verified", ""),
                                     "submodule": where}))
    return items


def load_agents(rep: Report, today: dt.date, records: dict[str, dict] | None = None) -> list[Item]:
    """Subagentes con las fechas de catalog/agents.yaml (o de `records`, si se pasa)."""
    registry = "catalog/agents.yaml"
    if records is None:
        try:
            records = read_agent_dates()
        except ValueError as exc:
            rep.err(registry, str(exc))
            return []
    items = []
    files = agent_files()
    for orphan in sorted(set(records) - {f.stem for f in files}):
        rep.err(registry, f"'{orphan}' ya no existe en adapters/: corre 'catalog'")
    for agent in files:
        where = str(agent.relative_to(ROOT))
        try:
            fm, _ = read_frontmatter(agent)
        except ValueError as exc:
            rep.err(where, str(exc))
            continue
        skills = fm.get("skills") or []
        if not isinstance(skills, list) or not all(isinstance(s, str) for s in skills):
            rep.err(where, "skills debe ser una lista de nombres")
            continue
        rec = records.get(agent.stem)
        if rec is None:
            rep.err(where, f"sin fechas en {registry}: corre 'catalog'")
            continue
        if rec["sha256"] != agent_hash(agent):
            rep.err(where, f"cambió y {registry} no lo refleja: corre 'catalog'")
            continue
        # Un día de margen: quien edita puede ir por delante de la zona horaria de CI.
        if parse_date(rec["updated"]) > today + dt.timedelta(days=1):
            rep.err(where, f"updated ({rec['updated']}) está en el futuro en {registry}")
            continue
        review = add_months(parse_date(rec["updated"]), AGENT_MONTHS).isoformat()
        items.append(Item("agent", str(fm.get("name", agent.stem)), where, rec["added"],
                          rec["updated"], review, volatility="tooling",
                          extra={"model": fm.get("model", ""), "skills": skills}))
    return items


def collect(today: dt.date, agent_dates: dict[str, dict] | None = None
            ) -> tuple[list[Item], Report, dict]:
    rep = Report()
    items = load_own("skills", "own", rep, today)
    items += load_own("standalone", "standalone", rep, today)
    vendor = load_vendor(rep, today)
    items += vendor
    community, entries = load_community(
        rep, {d.name for d in (ROOT / "vendor").glob("*/") if d.is_dir()})
    items += community
    frontend_items, frontend = load_frontend(rep, today)
    items += frontend_items
    items += load_external(rep, entries)
    items += load_agents(rep, today, agent_dates)
    names = [i.name for i in items
             if i.kind in ("own", "standalone", "vendor", "external", "frontend")]
    for dup in sorted({n for n in names if names.count(n) > 1}):
        rep.err("kit", f"nombre de skill duplicado entre carpetas: {dup}")
    for it in items:
        if it.status in ("incomplete", "deprecated") or not it.review_by:
            if it.status == "incomplete":
                rep.warn(it.path, "marcado como incompleto (metadata.status=incomplete)")
            continue
        days = (parse_date(it.review_by) - today).days
        label = f"[{it.kind}] {it.name} — review-by {it.review_by}"
        if days < 0:
            rep.stale.append(f"{label} (vencido hace {-days} días)")
        elif days <= SOON_DAYS:
            rep.soon.append(f"{label} (vence en {days} días)")
    return items, rep, frontend


# --------------------------------------------------------------------------- CATALOG.md
def _cell(value) -> str:
    """Texto seguro para una celda Markdown (sin saltos ni pipes sin escapar)."""
    return str(value).replace("|", "\\|").replace("\n", " ")


def _code_span(value) -> str:
    """Code span de Markdown que tolera backticks internos (comandos con rutas)."""
    text = _cell(value)
    ticks = "`"
    while ticks in text:
        ticks += "`"
    pad = " " if text.startswith("`") or text.endswith("`") else ""
    return f"{ticks}{pad}{text}{pad}{ticks}"


def _install_value(value) -> str:
    """Los comandos van en code span; las instrucciones 'No instalar' van en prosa."""
    text = _cell(value)
    return text if text.startswith("No instalar") else _code_span(text)


def render_frontend(frontend: dict, today: dt.date) -> list[str]:
    """Sección del registro de recursos anti-slop de frontend/UI, solo metadata."""
    entries = frontend.get("entries") or []
    if not entries:
        return []
    out = [
        "", "## Recursos externos anti-AI-slop para frontend/UI (bajo demanda)", "",
        "Registro **solo de metadata**: estas herramientas no se instalan, clonan ni "
        "agregan como dependencia. Se activan cuando un proyecto o tarea concreta lo "
        "requiera (Lazy Install). Fuente: "
        "[`catalog/frontend-anti-slop.yaml`](catalog/frontend-anti-slop.yaml).", "",
        "### Reglas operativas", "",
    ]
    for idx, rule in enumerate(frontend.get("rules") or [], 1):
        out.append(f"{idx}. **{_cell(rule.get('label', ''))}.** "
                   f"{_cell(rule.get('text', ''))}")
    out += ["", "### Catálogo por capas", ""]
    by_layer: dict[str, list[dict]] = {}
    for entry in entries:
        by_layer.setdefault(entry.get("layer", ""), []).append(entry)
    for layer in frontend.get("layers") or []:
        group = by_layer.get(layer.get("id", ""))
        if not group:
            continue
        out += [f"#### {_cell(layer.get('title', ''))}", ""]
        for entry in group:
            repo = entry.get("repo", "")
            url = f"https://github.com/{repo}"
            if entry.get("path"):
                url += f"/blob/HEAD/{entry['path']}"
            meta = (f"`{_cell(entry.get('kind', ''))}` · {_cell(entry.get('license', ''))} "
                    f"· commit `{entry.get('upstream-commit', '')}`")
            if entry.get("upstream-version"):
                meta += f" · v{entry['upstream-version']}"
            review_by = entry.get("review-by", "")
            try:
                status = freshness(review_by, today, relative=False)
            except (TypeError, ValueError):
                status = "—"
            meta += (f" · verificado {_cell(entry.get('verified', ''))}"
                     f" · revisar antes de {_cell(review_by)} ({status})")
            out.append(f"- **[`{_cell(entry.get('name', ''))}`]({url})** — {meta}")
            out.append(f"  - **Propósito:** {_cell(entry.get('purpose', ''))}")
            installs = []
            for key, value in (entry.get("install") or {}).items():
                installs.append(f"{_code_span(key)}: {_install_value(value)}")
            out.append(f"  - **Instalación bajo demanda:** {'; '.join(installs)}")
            out.append("  - **Dependencias:** "
                       + " ".join(_cell(d) for d in entry.get("dependencies") or []))
            out.append(f"  - **Cuándo invocarla:** {_cell(entry.get('when', ''))}")
            out.append("  - **No coexistir con:** "
                       + " ".join(_cell(d) for d in entry.get("incompatible-with") or []))
            if entry.get("notes"):
                out.append(f"  - **Notas:** {_cell(entry['notes'])}")
            out.append("")
        out.append("")
    routing = frontend.get("routing") or {}
    out += ["### Matriz de exclusión mutua y routing", ""]
    for key in ("never-combine", "allowed"):
        block = routing.get(key) or {}
        heading = block.get("heading")
        if heading:
            out += [f"**{_cell(heading)}**", ""]
        for item in block.get("items") or []:
            out.append(f"- {item}")
        out.append("")
    out += [
        "**Recordatorio:** la Capa 1 (`DESIGN.md`) puede acompañar a cualquier skill; "
        "las capas 2 y 3 se usan en fases y contextos separados. No se ejecutó ningún "
        "comando de instalación al registrar este catálogo.", "",
    ]
    return out


def render_catalog(items: list[Item], today: dt.date, frontend: dict | None = None) -> str:
    def rows(kind):
        return sorted((i for i in items if i.kind == kind), key=lambda i: i.name)

    out = [
        "# Catálogo de dev-ai-toolkit",
        "",
        f"> Generado por `python3 scripts/toolkit.py catalog` el **{today.isoformat()}**. "
        "No editar a mano: la fuente de verdad es el frontmatter de cada skill, "
        "`vendor/*/SOURCE.md`, `catalog/community.yaml`, `catalog/agents.yaml` y `.gitmodules`.",
        ">",
        "> **Estado**: ✅ vigente · ⚠️ por vencer (≤30 días) · ⛔ vencido (revisar/actualizar) · "
        "🚧 incompleto · 🗄️ obsoleto. Ventanas de revisión: conceptual 12 meses, "
        "tooling 6, pricing 3, vendor/comunidad 3.",
        "",
        "## Skills propios (`skills/`)",
        "",
        "| Skill | Idioma | Volatilidad | Agregado | Actualizado | Revisar antes de | Estado |",
        "|---|---|---|---|---|---|---|",
    ]
    for i in rows("own"):
        out.append(f"| [`{i.name}`]({i.path}/SKILL.md) | {i.lang} | {i.volatility} | {i.added} "
                   f"| {i.updated} | {i.review_by} | {freshness(i.review_by, today, i.status, relative=False)} |")
    out += ["", "## Skills autocontenidos (`standalone/`)", "",
            "Se instalan aparte (submódulo o copia manual); `install.sh` no los enlaza.", "",
            "| Skill | Idioma | Volatilidad | Agregado | Actualizado | Revisar antes de | Estado |",
            "|---|---|---|---|---|---|---|"]
    for i in rows("standalone"):
        out.append(f"| [`{i.name}`]({i.path}/SKILL.md) | {i.lang} | {i.volatility} | {i.added} "
                   f"| {i.updated} | {i.review_by} | {freshness(i.review_by, today, i.status, relative=False)} |")
    out += ["", "## Skills de terceros copiados (`vendor/`)", "",
            "Copias sin modificar, fijadas a un commit. Ver `SOURCE.md` en cada carpeta.", "",
            "| Skill | Upstream | Commit | Fecha del commit | Sincronizado | Licencia "
            "| Revisar antes de | Estado |",
            "|---|---|---|---|---|---|---|---|"]
    for i in rows("vendor"):
        repo = i.origin.replace("https://github.com/", "")
        out.append(f"| [`{i.name}`]({i.path}/SKILL.md) | [{repo}]({i.origin}) | `{i.extra['commit']}` "
                   f"| {i.updated} | {i.added} | {i.license} | {i.review_by} "
                   f"| {freshness(i.review_by, today, relative=False)} |")
    out += ["", "## Skills de terceros por submódulo (`external/`)", "",
            "Siguen la rama upstream: `git submodule update --remote` (o el PR mensual de "
            "Dependabot) los trae al día. Clona con `--recurse-submodules`.", "",
            "**Stack**: `general` se instala siempre; el resto son *packs por stack* para "
            "**proyectos que usan esa herramienta** y se instalan solo con "
            "`./install.sh --project --stack auto` (o `--stack supabase,netlify,vercel,react`).", "",
            "| Skill | Stack | Upstream | Rama | Commit fijado | Fecha del commit | Licencia "
            "| Revisar antes de | Estado |",
            "|---|---|---|---|---|---|---|---|---|"]
    for i in sorted(rows("external"), key=lambda i: (i.extra["stack"] != "general",
                                                    i.extra["stack"], i.name)):
        repo = i.origin.replace("https://github.com/", "")
        out.append(f"| [`{i.name}`]({i.path}/SKILL.md) | {i.extra['stack']} "
                   f"| [{repo}]({i.origin}) | {i.extra['branch']} "
                   f"| `{i.extra['commit']}` | {i.updated} | {i.license} | {i.review_by} "
                   f"| {freshness(i.review_by, today, relative=False)} |")
    out += ["", "## Paquetes de la comunidad (`catalog/community.yaml`)", "",
            "| Paquete | Versión / commit | Fecha upstream | Verificado | Licencia "
            "| Recomendados | Integración | Revisar antes de | Estado |",
            "|---|---|---|---|---|---|---|---|---|"]
    for i in rows("community"):
        ver = i.extra["version"] if i.extra["version"] not in ("", "n/a") else ""
        vc = f"{ver} · `{i.extra['commit']}`" if ver else f"`{i.extra['commit']}`"
        rec = ", ".join(i.extra["recommended"]) or "—"
        if i.extra["submodule"]:
            ven = f"submódulo `{i.extra['submodule']}`"
        elif i.extra["vendored"]:
            ven = "vendor/: " + ", ".join(i.extra["vendored"])
        else:
            ven = "solo enlace"
        out.append(f"| [{i.path}](https://github.com/{i.path}) | {vc} | {i.updated} "
                   f"| {i.extra['verified']} | {i.license} | {rec} | {ven} | {i.review_by} "
                   f"| {freshness(i.review_by, today, relative=False)} |")
    out += render_frontend(frontend or {}, today)
    out += ["", "## Subagentes de Claude Code (`adapters/claude-code/agents/`)", "",
            "Fechas de `catalog/agents.yaml`; revisión a los 6 meses del último cambio "
            "(dependen de alias de modelo y campos de Claude Code).", "",
            "| Agente | Modelo | Skills precargados | Agregado | Actualizado "
            "| Revisar antes de | Estado |",
            "|---|---|---|---|---|---|---|"]
    for i in rows("agent"):
        skills = ", ".join(i.extra["skills"]) or "—"
        out.append(f"| [`{i.name}`]({i.path}) | {i.extra['model']} | {skills} | {i.added} "
                   f"| {i.updated} | {i.review_by} | {freshness(i.review_by, today, relative=False)} |")
    out.append("")
    return "\n".join(out)


# --------------------------------------------------------------------------- external
def cmd_external(fail_if_behind: bool) -> int:
    mods = submodules()
    rep = Report()
    _, frontend = load_frontend(rep, dt.date.today())
    if rep.errors:
        print("catalog/frontend-anti-slop.yaml tiene errores; corre 'validate'.")
    frontend_entries = frontend.get("entries") or []
    if not mods and not frontend_entries:
        print("No hay submódulos ni recursos externos bajo demanda.")
        return 0

    problems_any = False
    for sm in mods:
        ref = f"refs/heads/{sm['branch']}" if sm["branch"] else "HEAD"
        remote = git("ls-remote", sm["url"], ref)
        head = remote.split()[0] if remote else None
        pinned = sm["pinned"] or "?"
        if head is None:
            print(f"{sm['path']}: no se pudo consultar {sm['url']} ({ref})")
            problems_any = True
            continue
        if head == pinned:
            print(f"{sm['path']}: al día ({pinned[:7]}, {sm['branch'] or 'HEAD'})")
            continue
        problems_any = True
        count = ""
        if sm["initialized"]:
            git("fetch", "-q", "origin", sm["branch"] or "HEAD", cwd=ROOT / sm["path"])
            n = git("rev-list", "--count", f"{pinned}..{head}", cwd=ROOT / sm["path"])
            count = f", {n} commits detrás" if n else ""
        print(f"{sm['path']}: ATRASADO — fijado {pinned[:7]}, upstream {head[:7]}{count}. "
              f"Actualizar: git submodule update --remote {sm['path']}")

    if frontend_entries:
        print("\nRECURSOS EXTERNOS BAJO DEMANDA (catalog/frontend-anti-slop.yaml)")
        for entry in frontend_entries:
            repo = str(entry.get("repo", "")).strip()
            pinned = str(entry.get("upstream-commit", "")).strip()
            if not repo or not pinned:
                print(f"{entry.get('id', '?')}: sin repo/upstream-commit; corre 'validate'.")
                continue
            remote = git("ls-remote", f"https://github.com/{repo}.git", "HEAD")
            head = remote.split()[0] if remote else None
            if head is None:
                print(f"{repo}: no se pudo consultar upstream (HEAD)")
                problems_any = True
                continue
            if head.startswith(pinned):
                print(f"{repo}: al día ({pinned}, HEAD)")
                continue
            problems_any = True
            print(f"{repo}: ATRASADO — fijado {pinned}, upstream {head[:7]}. "
                  "Actualizar catalog/frontend-anti-slop.yaml "
                  "(upstream-commit, upstream-commit-date, verified, review-by) "
                  "y correr 'catalog'.")
    return 1 if (fail_if_behind and problems_any) else 0


# --------------------------------------------------------------------------- catalog
def catalog_header_date(text: str, today: dt.date) -> str:
    """Fecha del encabezado de CATALOG.md. ValueError si falta, se repite o no es creíble."""
    found = HEADER_RE.findall(text)
    if len(found) != 1:
        raise ValueError("falta el encabezado 'Generado por'" if not found
                         else "el encabezado 'Generado por' está repetido")
    if not is_date(found[0]):
        raise ValueError(f"el encabezado tiene una fecha inválida: {found[0]!r}")
    if parse_date(found[0]) > today + dt.timedelta(days=1):   # margen de zona horaria
        raise ValueError(f"el encabezado está fechado en el futuro: {found[0]}")
    return found[0]


def cmd_catalog(today: dt.date, reference: dt.date | None, check: bool,
                keep_agent_dates: bool) -> int:
    """Genera CATALOG.md y catalog/agents.yaml, o con `check` comprueba sin escribir."""
    problems = submodule_problems()
    records = None
    if not check:
        try:
            records = refresh_agent_dates(read_agent_dates(), today, keep_agent_dates)
        except ValueError as exc:
            problems.append(f"catalog/agents.yaml: {exc}")
    items, rep, frontend = collect(today, records)
    problems += [e for e in rep.errors if e not in problems]
    if problems:
        print(f"ERROR: {len(problems)} problema(s); "
              + ("no se puede comprobar CATALOG.md:" if check else "no se escribe CATALOG.md:"))
        for line in problems:
            print(f"  - {line}")
        return 1

    path = ROOT / "CATALOG.md"
    if not check:
        path.write_text(render_catalog(items, today, frontend), encoding="utf-8")
        (ROOT / "catalog" / "agents.yaml").write_text(render_agent_dates(records),
                                                      encoding="utf-8")
        print(f"CATALOG.md generado ({len(items)} elementos).")
        return 0

    outdated = "Regenera con 'python3 scripts/toolkit.py catalog'."
    try:
        current = path.read_text(encoding="utf-8")
        header = catalog_header_date(current, dt.date.today())
    except (OSError, ValueError) as exc:
        print(f"CATALOG.md no es válido: {exc}. {outdated}")
        return 1
    # Los estados "por vencer/vencido" se calculan con la fecha del encabezado (o --today):
    # así CI no falla solo porque cambió el día. Todo lo demás, encabezado incluido, debe
    # ser idéntico a lo generado.
    generated = render_catalog(items, reference or parse_date(header), frontend)
    generated = HEADER_RE.sub(lambda m: m.group(0).replace(m.group(1), header), generated, count=1)
    if generated.splitlines() == current.splitlines():
        print("CATALOG.md en sincronía.")
        return 0
    print(f"CATALOG.md desactualizado. {outdated}")
    return 1


# --------------------------------------------------------------------------- CLI
def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    v = sub.add_parser("validate", help="valida el kit y reporta vencidos")
    v.add_argument("--fail-on-stale", action="store_true",
                   help="exit 1 si hay elementos con review-by vencido")
    c = sub.add_parser("catalog", help="genera CATALOG.md")
    c.add_argument("--check", action="store_true",
                   help="comprueba si CATALOG.md está en sincronía sin escribirlo")
    c.add_argument("--keep-agent-dates", action="store_true",
                   help="no mueve `updated` de los agentes editados (cambios solo de formato)")
    e = sub.add_parser("external",
                       help="compara submódulos y recursos bajo demanda con upstream (usa red)")
    e.add_argument("--fail-if-behind", action="store_true",
                   help="exit 1 si algún submódulo o recurso va atrasado o no se pudo consultar")
    for p in (v, c):
        p.add_argument("--today", type=parse_date, default=None,
                       help="fecha de referencia (por defecto hoy; con catalog --check, "
                            "la fecha del encabezado de CATALOG.md)")
    args = ap.parse_args(argv)

    if args.cmd == "external":
        return cmd_external(args.fail_if_behind)

    today = args.today or dt.date.today()
    if args.cmd == "catalog":
        return cmd_catalog(today, args.today, args.check, args.keep_agent_dates)
    items, rep, _ = collect(today)

    for title, lines in (("ERRORES", rep.errors), ("AVISOS", rep.warnings),
                         ("VENCIDOS (review-by pasado)", rep.stale),
                         (f"VENCEN EN ≤{SOON_DAYS} DÍAS", rep.soon)):
        if lines:
            print(f"\n{title} ({len(lines)})")
            for line in lines:
                print(f"  - {line}")
    counts = {k: sum(1 for i in items if i.kind == k)
              for k in ("own", "standalone", "vendor", "external", "community",
                        "frontend", "agent")}
    print(f"\nRevisados: {counts}. Errores: {len(rep.errors)}, avisos: {len(rep.warnings)}, "
          f"vencidos: {len(rep.stale)}.")
    if rep.errors or (args.fail_on_stale and rep.stale):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
