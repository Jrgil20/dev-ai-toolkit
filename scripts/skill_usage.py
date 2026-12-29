#!/usr/bin/env python3
"""Telemetría local de invocaciones de skills (sin red, solo stdlib).

Registra únicamente `{ts, skill, trigger, source, commit}` en un JSONL fuera del
repositorio. Nunca guarda prompts, rutas ni contenido de archivos.

Subcomandos:
  log      Agrega una invocación (a mano o desde el stdin de un hook).
  report   Resumen por skill, reparto auto/manual y skills propios sin uso.

Uso:
  python3 scripts/skill_usage.py log --skill NAME [--trigger auto|manual]
                                     [--source NAME] [--state-dir DIR]
  python3 scripts/skill_usage.py log --from-hook [--source NAME] [--state-dir DIR]
  python3 scripts/skill_usage.py report [--days N] [--json] [--state-dir DIR]

Estado (precedencia): --state-dir → $DEV_AI_TOOLKIT_STATE_DIR →
$XDG_STATE_HOME/dev-ai-toolkit → ~/.local/state/dev-ai-toolkit, archivo usage.jsonl.

Ejemplos:
  python3 scripts/skill_usage.py log --skill code-review --trigger auto --source claude-code
  echo '{"tool_input":{"skill":"code-review"}}' | \\
    python3 scripts/skill_usage.py log --from-hook --source claude-code
  python3 scripts/skill_usage.py report --days 90
  python3 scripts/skill_usage.py report --json --state-dir /tmp/estado

Requiere: Python 3.9+ y git (para el commit; si falla se registra "unknown").
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
SOURCE_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$")
TRIGGERS = ("auto", "manual")
DEFAULT_DAYS = 30
STATE_FILE = "usage.jsonl"
FIELDS = ("ts", "skill", "trigger", "source", "commit")


# --------------------------------------------------------------------------- estado
def resolve_state_dir(cli_value: str | None) -> Path:
    """Precedencia: --state-dir → entorno → XDG → ~/.local/state."""
    if cli_value:
        return Path(cli_value).expanduser()
    env = os.environ.get("DEV_AI_TOOLKIT_STATE_DIR", "").strip()
    if env:
        return Path(env).expanduser()
    xdg = os.environ.get("XDG_STATE_HOME", "").strip()
    if xdg:
        return Path(xdg).expanduser() / "dev-ai-toolkit"
    return Path.home() / ".local" / "state" / "dev-ai-toolkit"


def state_file(state_dir: Path) -> Path:
    return state_dir / STATE_FILE


def utc_now() -> dt.datetime:
    return dt.datetime.now(dt.timezone.utc)


def iso_utc(when: dt.datetime) -> str:
    return when.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def parse_ts(value) -> dt.datetime | None:
    if not isinstance(value, str):
        return None
    try:
        when = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if when.tzinfo is None:
        when = when.replace(tzinfo=dt.timezone.utc)
    return when


def git_commit() -> str:
    """SHA corto del HEAD del repo del script; "unknown" si git no está disponible."""
    try:
        out = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
                             capture_output=True, text=True, check=True, timeout=10)
    except (subprocess.CalledProcessError, FileNotFoundError, OSError,
            subprocess.TimeoutExpired):
        return "unknown"
    return out.stdout.strip() or "unknown"


def append_record(path: Path, record: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, ensure_ascii=False) + "\n")


# --------------------------------------------------------------------------- log
def skill_from_hook(data) -> str | None:
    """tool_input.skill → tool_input.name → skill (solo strings no vacíos)."""
    if not isinstance(data, dict):
        return None
    tool_input = data.get("tool_input")
    if isinstance(tool_input, dict):
        for key in ("skill", "name"):
            value = tool_input.get(key)
            if isinstance(value, str) and value.strip():
                return value.strip()
    value = data.get("skill")
    if isinstance(value, str) and value.strip():
        return value.strip()
    return None


def normalize_skill(value) -> str | None:
    """Acepta 'plugin:skill' (se queda con el nombre) y rechaza lo que no cumple NAME_RE."""
    if not isinstance(value, str):
        return None
    name = value.strip()
    if ":" in name:
        name = name.rsplit(":", 1)[-1].strip()
    return name if NAME_RE.fullmatch(name) else None


def slurp_stdin() -> str:
    try:
        return sys.stdin.read()
    except (OSError, UnicodeDecodeError):
        return ""


def log_from_hook(args) -> int:
    """Ruta de hook: cualquier fallo termina en 0 y en silencio."""
    try:
        raw = slurp_stdin()
        if not raw.strip():
            return 0
        try:
            data = json.loads(raw)
        except (json.JSONDecodeError, ValueError):
            return 0
        skill = normalize_skill(skill_from_hook(data))
        if not skill:
            return 0
        if not SOURCE_RE.fullmatch(args.source or ""):
            return 0
        trigger = args.trigger or "auto"
        record = {
            "ts": iso_utc(utc_now()),
            "skill": skill,
            "trigger": trigger,
            "source": args.source,
            "commit": git_commit(),
        }
        append_record(state_file(resolve_state_dir(args.state_dir)), record)
    except Exception:  # un hook jamás debe romper la sesión del agente
        return 0
    return 0


def log_manual(args) -> int:
    skill = (args.skill or "").strip()
    if not skill:
        print("error: log requiere --skill NAME (o --from-hook)", file=sys.stderr)
        return 2
    if not NAME_RE.fullmatch(skill):
        print(f"error: nombre de skill inválido: {skill!r} "
              "(debe cumplir ^[a-z0-9]+(-[a-z0-9]+)*$)", file=sys.stderr)
        return 2
    if not SOURCE_RE.fullmatch(args.source or ""):
        print(f"error: --source inválido: {args.source!r} "
              "(solo letras, dígitos, '.', '_' y '-', hasta 40; sin rutas ni espacios)", file=sys.stderr)
        return 2
    record = {
        "ts": iso_utc(utc_now()),
        "skill": skill,
        "trigger": args.trigger or "manual",
        "source": args.source,
        "commit": git_commit(),
    }
    try:
        append_record(state_file(resolve_state_dir(args.state_dir)), record)
    except OSError as exc:
        print(f"error: no se pudo escribir el estado: {exc}", file=sys.stderr)
        return 2
    return 0


def cmd_log(args) -> int:
    return log_from_hook(args) if args.from_hook else log_manual(args)


# --------------------------------------------------------------------------- report
def load_events(path: Path) -> tuple[list[dict], int]:
    """Eventos válidos y cantidad de líneas ignoradas. Nunca aborta por una línea rota."""
    if not path.exists():
        return [], 0
    events: list[dict] = []
    malformed = 0
    try:
        with path.open(encoding="utf-8", errors="replace") as fh:
            for lineno, line in enumerate(fh, 1):
                line = line.strip()
                if not line:
                    continue
                try:
                    rec = json.loads(line)
                except (json.JSONDecodeError, ValueError):
                    malformed += 1
                    print(f"aviso: {path.name} línea {lineno}: JSON malformado (ignorada)",
                          file=sys.stderr)
                    continue
                skill = rec.get("skill") if isinstance(rec, dict) else None
                trigger = rec.get("trigger") if isinstance(rec, dict) else None
                when = parse_ts(rec.get("ts")) if isinstance(rec, dict) else None
                if (not isinstance(skill, str) or not NAME_RE.fullmatch(skill)
                        or trigger not in TRIGGERS or when is None):
                    malformed += 1
                    print(f"aviso: {path.name} línea {lineno}: registro inválido (ignorada)",
                          file=sys.stderr)
                    continue
                events.append({"ts": when, "skill": skill, "trigger": trigger})
    except OSError as exc:
        print(f"aviso: no se pudo leer {path}: {exc}", file=sys.stderr)
        return [], malformed
    return events, malformed


def read_added(skill_md: Path) -> str:
    """Fecha `metadata.added` del frontmatter, sin PyYAML (solo la necesita el reporte)."""
    try:
        text = skill_md.read_text(encoding="utf-8")
    except OSError:
        return ""
    if not text.startswith("---"):
        return ""
    end = text.find("\n---", 3)
    if end == -1:
        return ""
    block = text[:end]
    meta = re.search(r"(?m)^metadata:\s*$", block)
    if meta:
        block = block[meta.end():]
    found = re.search(r"(?m)^\s+added:\s*['\"]?(\d{4}-\d{2}-\d{2})['\"]?\s*$", block)
    return found.group(1) if found else ""


def own_skills() -> list[dict]:
    skills: list[dict] = []
    for base in ("skills", "standalone"):
        for skill_md in sorted((ROOT / base).glob("*/SKILL.md")):
            skills.append({"skill": skill_md.parent.name, "kind": base,
                           "added": read_added(skill_md)})
    return skills


def build_report(state_dir: Path, days: int) -> dict:
    path = state_file(state_dir)
    now = utc_now()
    cutoff = now - dt.timedelta(days=days)
    events, malformed = load_events(path)
    recent = [e for e in events if e["ts"] >= cutoff]

    grouped: dict[str, dict] = {}
    for event in recent:
        row = grouped.setdefault(event["skill"], {"skill": event["skill"], "uses": 0,
                                                  "auto": 0, "manual": 0, "last": None})
        row["uses"] += 1
        row[event["trigger"]] += 1
        if row["last"] is None or event["ts"] > row["last"]:
            row["last"] = event["ts"]

    rows = []
    for row in sorted(grouped.values(), key=lambda r: (-r["uses"], r["skill"])):
        last = row["last"].astimezone(dt.timezone.utc)
        rows.append({"skill": row["skill"], "uses": row["uses"],
                     "last_used": iso_utc(last),
                     "auto": row["auto"], "manual": row["manual"]})

    used = {row["skill"] for row in rows}
    unused = sorted((s for s in own_skills() if s["skill"] not in used),
                    key=lambda s: s["skill"])
    total = len(recent)
    return {
        "generated_at": iso_utc(now),
        "days": days,
        "state_dir": str(state_dir),
        "state_file": str(path),
        "total": total,
        "auto": sum(r["auto"] for r in rows),
        "manual": sum(r["manual"] for r in rows),
        "malformed": malformed,
        "skills": rows,
        "unused": unused,
    }


def render_text(data: dict) -> str:
    lines = [
        f"Telemetría de skills — últimos {data['days']} días",
        f"Estado: {data['state_file']}",
        "",
        f"Total de eventos: {data['total']} "
        f"(auto: {data['auto']} | manual: {data['manual']})",
    ]
    if data["skills"]:
        lines += ["", "Usos por skill:"]
        for row in data["skills"]:
            last = row["last_used"][:16].replace("T", " ")
            uses = "uso" if row["uses"] == 1 else "usos"
            lines.append(f"  - {row['skill']}: {row['uses']} {uses} · último {last} "
                         f"· auto {row['auto']} / manual {row['manual']}")
    else:
        lines += ["", "No hay eventos en el periodo."]
    lines += ["", "Skills propios sin uso en el periodo (candidatos a retiro):"]
    if data["unused"]:
        for item in data["unused"]:
            added = f"added {item['added']}" if item["added"] else "added desconocido"
            lines.append(f"  - {item['skill']} ({added})")
    else:
        lines.append("  - ninguno")
    lines += ["", "No se registran prompts, rutas ni contenido de archivos."]
    return "\n".join(lines)


def cmd_report(args) -> int:
    state_dir = resolve_state_dir(args.state_dir)
    data = build_report(state_dir, args.days)
    if args.json:
        print(json.dumps(data, indent=2, ensure_ascii=False))
    else:
        print(render_text(data))
    return 0


# --------------------------------------------------------------------------- CLI
def main(argv=None) -> int:
    ap = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    log = sub.add_parser("log", help="registra una invocación de skill",
                         description="Registra una invocación de skill. Desde un hook, "
                                     "usa --from-hook y el JSON del stdin.")
    mode = log.add_mutually_exclusive_group()
    mode.add_argument("--skill", metavar="NAME", help="nombre del skill invocado")
    mode.add_argument("--from-hook", action="store_true",
                      help="lee el JSON del hook por stdin; nunca falla ni escribe ruido")
    log.add_argument("--trigger", choices=TRIGGERS, default=None,
                     help="cómo se disparó: auto (por defecto con --from-hook) o "
                          "manual (por defecto a mano)")
    log.add_argument("--source", default="unknown", metavar="NAME",
                     help="agente o mecanismo que invocó (por defecto: unknown)")
    log.add_argument("--state-dir", metavar="DIR",
                     help="directorio de estado (por defecto: entorno/XDG/HOME)")
    log.set_defaults(func=cmd_log)

    report = sub.add_parser("report", help="resume el uso y detecta skills sin uso",
                            description="Usos por skill, último uso, reparto auto/manual "
                                        "y skills propios sin uso en el periodo.")
    report.add_argument("--days", type=int, default=DEFAULT_DAYS, metavar="N",
                        help=f"ventana en días (por defecto: {DEFAULT_DAYS})")
    report.add_argument("--json", action="store_true", help="salida JSON")
    report.add_argument("--state-dir", metavar="DIR",
                        help="directorio de estado (por defecto: entorno/XDG/HOME)")
    report.set_defaults(func=cmd_report)

    args = ap.parse_args(argv)
    if args.cmd == "report" and args.days <= 0:
        report.error("--days debe ser un entero positivo")
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
