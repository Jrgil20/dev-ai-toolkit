#!/usr/bin/env python3
"""Evals mínimos por skill y circuito local de activación.

Subcomandos:
  validate   Valida evals/<skill>/: skill existente en skills/ o standalone/,
             triggers.yaml (conteos, frases no vacías y duplicados) y prompts.md.
             `_template` (y cualquier carpeta que empiece por '_' o '.') se ignora.
  sheet      Imprime una hoja de ejecución para registrar disparo, trayectoria,
             resultado y notas, con recordatorio de ablación.
  list       Lista los skills que tienen evals.
  run        Circuito 1 (laptop): ejecuta cada caso contra el CLI `opencode`
             o `agy` en un cwd temporal y registra si el skill se activó. Lo
             lanza una persona; los tests usan CLIs falsos y nunca llaman
             modelos. Ctrl-C, SIGTERM, SIGHUP y el timeout terminan el CLI y
             su grupo de procesos (no un hijo que cree otra sesión).

Uso:
  python3 scripts/eval_kit.py validate [--root DIR] [--strict]
  python3 scripts/eval_kit.py sheet SKILL [--root DIR]
  python3 scripts/eval_kit.py list [--root DIR]
  python3 scripts/eval_kit.py run SKILL [--runner opencode|agy] [--model M]
                            [--case all|must|must-not] [--timeout S]
                            [--out PATH] [--dry-run] [--json] [--fail-on-miss]
                            [--root DIR]

Códigos de salida de `run`:
  0      casos ejecutados (con --fail-on-miss: sin fallos ni errores)
  1      --fail-on-miss con algún caso fallido o con error
  2      uso inválido, informe que no se pudo guardar o todos los casos con error
  128+N  interrumpido por la señal N (130 con Ctrl-C, 143 con SIGTERM)

Requiere: Python 3.9+ y PyYAML (pip install pyyaml).
"""
from __future__ import annotations

import argparse
import datetime
import errno
import json
import math
import os
import re
import shlex
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import uuid
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    sys.exit("Falta PyYAML: pip install pyyaml")

ROOT = Path(__file__).resolve().parent.parent
MIN_TRIGGERS = 3
MIN_NOT_TRIGGERS = 2
MIN_PROMPTS = 2
DEFAULT_RUN_TIMEOUT = 120.0
MAX_RUN_TIMEOUT = 86400.0
RUNNERS = ("opencode", "agy")
DEFAULT_RUNNER = "opencode"
# Cada prompt de prompts.md es una sección de nivel 2 ("## ...").
PROMPT_RE = re.compile(r"^##\s+\S", re.MULTILINE)
SECTION_RE = re.compile(r"^##\s+(.+)$", re.MULTILINE)


# --------------------------------------------------------------------------- modelo
@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def err(self, msg: str):
        self.errors.append(msg)

    def warn(self, msg: str):
        self.warnings.append(msg)


@dataclass
class CaseResult:
    case_id: str
    group: str          # must | must-not
    prompt: str
    invoked: list[str]
    error: str | None
    duration: float


# --------------------------------------------------------------------------- utilidades
def eval_dirs(root: Path) -> list[Path]:
    """Subdirectorios de evals/, sin plantillas ni carpetas ocultas."""
    base = root / "evals"
    if not base.is_dir():
        return []
    return sorted(p for p in base.iterdir() if p.is_dir() and not p.name.startswith(("_", ".")))


def find_skill(root: Path, name: str) -> Path | None:
    for base in ("skills", "standalone"):
        candidate = root / base / name / "SKILL.md"
        if candidate.is_file():
            return candidate
    return None


def phrases(value) -> list[str]:
    """Frases de una lista YAML, descartando entradas no textuales o vacías."""
    if not isinstance(value, list):
        return []
    return [v.strip() for v in value if isinstance(v, str) and v.strip()]


def load_triggers(path: Path, rep: Report) -> dict | None:
    try:
        data = yaml.safe_load(path.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        rep.err(f"YAML inválido en triggers.yaml: {exc}")
        return None
    except (OSError, UnicodeDecodeError) as exc:
        rep.err(f"no se pudo leer triggers.yaml: {exc}")
        return None
    if not isinstance(data, dict):
        rep.err("triggers.yaml debe ser un mapa con must_trigger y must_not_trigger")
        return None
    return data


def check_phrase_list(data: dict, key: str, minimum: int, rep: Report) -> list[str]:
    if key not in data:
        rep.err(f"falta '{key}' en triggers.yaml")
        return []
    value = data[key]
    if not isinstance(value, list):
        rep.err(f"'{key}' debe ser una lista de frases")
        return []
    valid = phrases(value)
    blank = len(value) - len(valid)
    if blank:
        rep.err(f"'{key}' tiene {blank} entrada(s) vacía(s) o no textual(es)")
    if len(valid) < minimum:
        rep.err(f"'{key}' necesita al menos {minimum} frases no vacías (tiene {len(valid)})")
    folded = [p.casefold() for p in valid]
    dups = sorted({p for p in valid if folded.count(p.casefold()) > 1})
    if dups:
        rep.err(f"'{key}' tiene frases duplicadas: " + ", ".join(f'"{d}"' for d in dups))
    return valid


def check_overlap(must: list[str], must_not: list[str], rep: Report):
    other = {p.casefold() for p in must_not}
    shared = sorted({p for p in must if p.casefold() in other})
    if shared:
        rep.err("frases duplicadas entre must_trigger y must_not_trigger: "
                + ", ".join(f'"{s}"' for s in shared))


# --------------------------------------------------------------------------- validate
def validate_one(root: Path, sdir: Path, strict: bool, rep: Report):
    name = sdir.name
    if find_skill(root, name) is None:
        rep.err(f"no existe skills/{name}/SKILL.md ni standalone/{name}/SKILL.md")

    triggers = sdir / "triggers.yaml"
    if not triggers.is_file():
        rep.err("falta triggers.yaml")
    else:
        data = load_triggers(triggers, rep)
        if data is not None:
            must = check_phrase_list(data, "must_trigger", MIN_TRIGGERS, rep)
            must_not = check_phrase_list(data, "must_not_trigger", MIN_NOT_TRIGGERS, rep)
            check_overlap(must, must_not, rep)
            notes = data.get("notes")
            if notes is not None and not isinstance(notes, str):
                rep.err("'notes' debe ser texto")

    prompts = sdir / "prompts.md"
    if not prompts.is_file():
        if strict:
            rep.err("falta prompts.md (obligatorio con --strict)")
        else:
            rep.warn("falta prompts.md (aviso; usa --strict para exigirlo)")
    else:
        try:
            count = len(PROMPT_RE.findall(prompts.read_text(encoding="utf-8")))
        except OSError as exc:
            rep.err(f"no se pudo leer prompts.md: {exc}")
            return
        if count < MIN_PROMPTS:
            rep.err(f"prompts.md necesita al menos {MIN_PROMPTS} secciones '## ' "
                    f"con un prompt cada una (tiene {count})")


def cmd_validate(root: Path, strict: bool) -> int:
    dirs = eval_dirs(root)
    if not dirs:
        print(f"ERROR  evals: no hay subdirectorios de evals en {root}")
        print("\nRevisados: 0 eval(s). Errores: 1, avisos: 0.")
        return 1

    total_err = total_warn = 0
    for sdir in dirs:
        rep = Report()
        validate_one(root, sdir, strict, rep)
        status = "ERROR" if rep.errors else ("WARN" if rep.warnings else "OK")
        print(f"[{status}] evals/{sdir.name}")
        for line in rep.errors:
            print(f"  - {line}")
        for line in rep.warnings:
            print(f"  - {line}")
        total_err += len(rep.errors)
        total_warn += len(rep.warnings)

    print(f"\nRevisados: {len(dirs)} eval(s). "
          f"Errores: {total_err}, avisos: {total_warn}.")
    return 1 if total_err else 0


# --------------------------------------------------------------------------- sheet
def read_prompt_sections(path: Path) -> list[tuple[str, str]]:
    text = path.read_text(encoding="utf-8")
    matches = list(SECTION_RE.finditer(text))
    sections = []
    for i, match in enumerate(matches):
        start = match.end()
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        sections.append((match.group(1).strip(), text[start:end].strip()))
    return sections


def cmd_sheet(root: Path, name: str) -> int:
    sdir = root / "evals" / name
    if not sdir.is_dir():
        print(f"ERROR: no existen evals para '{name}' en {sdir}", file=sys.stderr)
        return 1

    rep = Report()
    triggers = sdir / "triggers.yaml"
    data = None
    if not triggers.is_file():
        rep.err("falta triggers.yaml")
    else:
        data = load_triggers(triggers, rep)
    if rep.errors:
        for line in rep.errors:
            print(f"ERROR: {line}", file=sys.stderr)
        return 1
    data = data or {}
    must = phrases(data.get("must_trigger"))
    must_not = phrases(data.get("must_not_trigger"))

    print(f"Hoja de ejecución — evals/{name} (skill: {name})")
    skill_md = find_skill(root, name)
    if skill_md is not None:
        print(f"Definición: {skill_md.relative_to(root)}")
    print("Ejecuta cada prompt tal cual, sin nombrar el skill. Marca si se activó solo.")
    print()
    for title, items, prefix in (("Casos que DEBEN activar el skill", must, "D"),
                                 ("Casos adyacentes que NO deben activar", must_not, "N")):
        print(f"## {title}")
        print()
        print("| # | Prompt | ¿Auto-disparó? | Trayectoria | Resultado | Notas |")
        print("|---|---|---|---|---|---|")
        for i, phrase in enumerate(items, 1):
            print(f"| {prefix}{i} | {phrase} | ☐ Sí ☐ No | | | |")
        if not items:
            print("| — | (sin casos en triggers.yaml) | | | | |")
        print()

    prompts = sdir / "prompts.md"
    print("## Prompts de resultado")
    print()
    if prompts.is_file():
        sections = read_prompt_sections(prompts)
        for i, (title, body) in enumerate(sections, 1):
            numbered = re.match(r"^\d+[.)]\s", title)
            print(f"### {title}" if numbered else f"### {i}. {title}")
            for line in body.splitlines():
                print(f"    {line.strip()}")
            print()
        if not sections:
            print("(prompts.md no tiene secciones '## ')")
            print()
    else:
        print("(sin prompts.md: agrega al menos 2 prompts reales con resultado esperado)")
        print()

    print("## Ablación")
    print()
    print("1. Ejecuta el mismo prompt con el skill activo y sin el skill.")
    print("2. Compara ambas salidas a ciegas y anota qué cambió (trayectoria y calidad).")
    print("3. Si no hay diferencia medible, ajusta la description o el cuerpo del skill.")
    print()
    print("## Guía de acierto")
    print()
    print("- Disparo: 70–90 % en must_trigger y ningún falso positivo en must_not_trigger.")
    print("- Un 100 % puede significar que el eval no mide nada: usa casos menos obvios.")
    print("- Anota fecha, metadata.updated del skill y modelo usado en las notas.")
    return 0


# --------------------------------------------------------------------------- list
def cmd_list(root: Path) -> int:
    dirs = eval_dirs(root)
    if not dirs:
        print("No hay skills con evals.")
        return 0
    for sdir in dirs:
        print(sdir.name)
    return 0


# --------------------------------------------------------------------------- run
def parse_skill_event(event: dict) -> set[str]:
    """Nombres de skill de un evento tool_use del CLI opencode.

    Acepta `part.tool` o `tool` en la raíz y busca el nombre en
    `state.input.name`, `state.input.id` y `state.rawInput` (JSON serializado).
    """
    part = event.get("part")
    part = part if isinstance(part, dict) else {}
    tool = part.get("tool") or event.get("tool")
    if tool != "skill":
        return set()
    state = part.get("state")
    if not isinstance(state, dict):
        state = event.get("state")
    if not isinstance(state, dict):
        state = {}

    names: set[str] = set()

    def collect(value):
        if isinstance(value, str):
            try:
                value = json.loads(value)
            except json.JSONDecodeError:
                return
        if isinstance(value, dict):
            for key in ("name", "id"):
                name = value.get(key)
                if isinstance(name, str) and name.strip():
                    names.add(name.strip())
        elif isinstance(value, str) and value.strip():
            names.add(value.strip())

    collect(state.get("input"))
    collect(state.get("rawInput"))
    return names


def parse_opencode_output(text: str) -> tuple[list[dict], set[str]]:
    """Eventos JSONL válidos y skills invocados; las líneas rotas se ignoran."""
    events: list[dict] = []
    invoked: set[str] = set()
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if not isinstance(event, dict):
            continue
        events.append(event)
        if event.get("type") == "tool_use":
            invoked |= parse_skill_event(event)
    return events, invoked


def describe_event_error(events: list[dict]) -> str | None:
    for event in events:
        if event.get("type") != "error":
            continue
        error = event.get("error")
        if isinstance(error, dict):
            name = error.get("name") or error.get("type") or "error"
            data = error.get("data")
            message = data.get("message") if isinstance(data, dict) else None
            return f"{name}: {message}" if message else str(name)
        if isinstance(error, str) and error.strip():
            return error.strip()
        return "evento 'error' del proveedor"
    return None


def parse_agy_skill_path(raw_path: str) -> str | None:
    """Extrae el nombre del skill si la ruta apunta a .../skills/<name>/SKILL.md
    o .../standalone/<name>/SKILL.md."""
    cleaned = raw_path.strip().replace("\\", "/")
    if not cleaned:
        return None
    p = Path(cleaned)
    if p.name == "SKILL.md" and len(p.parts) >= 3 and p.parent.parent.name in ("skills", "standalone"):
        return p.parent.name
    return None


def parse_agy_output(text: str) -> tuple[list[dict], set[str]]:
    """Eventos JSONL válidos de `agy --output-format stream-json` y skills leídos/invocados."""
    events: list[dict] = []
    invoked: set[str] = set()
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if not isinstance(event, dict):
            continue
        events.append(event)
        if event.get("event") != "step_update":
            continue
        su = event.get("step_update")
        if not isinstance(su, dict) or su.get("step_type") != "tool":
            continue
        tool_info = su.get("tool_info")
        tool_info = tool_info if isinstance(tool_info, dict) else {}
        tool_name = su.get("tool_name") or tool_info.get("name")
        params = tool_info.get("parameters")
        params = params if isinstance(params, dict) else {}
        if tool_name in ("read_file", "view_file"):
            raw_path = params.get("Path") or params.get("path") or params.get("AbsolutePath")
            if isinstance(raw_path, str) and raw_path.strip():
                skill_name = parse_agy_skill_path(raw_path)
                if skill_name:
                    invoked.add(skill_name)
        elif tool_name == "skill":
            for key in ("name", "id"):
                name = params.get(key)
                if isinstance(name, str) and name.strip():
                    invoked.add(name.strip())
    return events, invoked


def describe_agy_error(events: list[dict]) -> str | None:
    for event in events:
        if event.get("event") == "result":
            res = event.get("result")
            if isinstance(res, dict) and (res.get("status") == "ERROR" or res.get("error")):
                return str(res.get("error") or res.get("finished_reason") or "error de agy")
        if event.get("event") == "error" or event.get("type") == "error":
            error = event.get("error")
            if isinstance(error, dict):
                name = error.get("name") or error.get("type") or "error"
                data = error.get("data")
                message = data.get("message") if isinstance(data, dict) else None
                return f"{name}: {message}" if message else str(name)
            if isinstance(error, str) and error.strip():
                return error.strip()
            return "error de agy"
    return None


def short(text: str, limit: int = 160) -> str:
    text = " ".join(text.split())
    return text if len(text) <= limit else text[: limit - 1] + "…"


def run_command(prompt: str, model: str | None,
                runner: str = DEFAULT_RUNNER,
                timeout: float = DEFAULT_RUN_TIMEOUT) -> list[str]:
    if runner == "agy":
        cmd = ["agy", "-p", prompt, "--output-format", "stream-json",
               "--print-timeout", f"{max(1, int(timeout))}s"]
        if model:
            cmd += ["--model", model]
        return cmd
    cmd = ["opencode", "run", "--format", "json", "--archived"]
    if model:
        cmd += ["--model", model]
    cmd.append(prompt)
    return cmd


class Interrupted(BaseException):
    """Señal de terminación recibida mientras corren los casos."""

    def __init__(self, signum: int):
        super().__init__(signum)
        self.signum = signum


class SignalGuard:
    """Convierte SIGINT/SIGTERM/SIGHUP en `Interrupted` para poder limpiar.

    El CLI corre en su propia sesión, así que Ctrl-C no le llega: hay que terminarlo
    aquí. `held()` aplaza la señal en los tramos que no deben quedar a medias
    (crear el proceso sin guardarlo todavía, o limpiar).
    """
    NAMES = ("SIGINT", "SIGTERM", "SIGHUP")

    def __init__(self):
        self.pending: int | None = None
        self.raised = False
        self.depth = 0

    def _handle(self, signum, _frame):
        if self.pending is None:
            self.pending = signum
        self._deliver()

    def _deliver(self):
        if self.pending is not None and not self.raised and self.depth == 0:
            self.raised = True
            raise Interrupted(self.pending)

    @contextmanager
    def held(self):
        self.depth += 1
        try:
            yield
        finally:
            self.depth -= 1
        self._deliver()

    @contextmanager
    def installed(self):
        previous = {}
        for name in self.NAMES:
            signum = getattr(signal, name, None)
            # Una señal ya ignorada (nohup, segundo plano) sigue ignorada.
            if signum is None or signal.getsignal(signum) in (signal.SIG_IGN, None):
                continue
            previous[signum] = signal.signal(signum, self._handle)
        try:
            yield
        finally:
            for signum, handler in previous.items():
                signal.signal(signum, handler)


def stop_group(proc: subprocess.Popen) -> None:
    """Mata el grupo del CLI (pgid == pid por start_new_session) y suelta sus tuberías."""
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        pass
    # Sin volver a leer: un descendiente en otra sesión puede retener la tubería.
    for pipe in (proc.stdout, proc.stderr):
        if pipe:
            pipe.close()


def run_case(guard: SignalGuard, skill: str, case_id: str, group: str,
             prompt: str, model: str | None, timeout: float,
             runner: str = DEFAULT_RUNNER) -> CaseResult:
    cmd = run_command(prompt, model, runner, timeout)
    case_dir = tempfile.mkdtemp(prefix="eval-kit-")
    env = os.environ.copy()
    # Los skills con efectos secundarios (p. ej. log-papercut) deben escribir
    # dentro del caso, no en el repo real.
    env["PAPERCUTS_ROOT"] = case_dir
    started = time.monotonic()
    invoked: set[str] = set()
    error: str | None = None
    proc_timeout = timeout + 15 if runner == "agy" else timeout
    proc: subprocess.Popen | None = None
    finished = False
    try:
        with guard.held():
            proc = subprocess.Popen(cmd, cwd=case_dir, stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, text=True,
                                    encoding="utf-8", errors="replace", env=env,
                                    start_new_session=True)
        try:
            out_text, err_text = proc.communicate(timeout=proc_timeout)
            finished = True
        except subprocess.TimeoutExpired:
            error = f"timeout de {timeout:g}s"
        else:
            if runner == "agy":
                events, invoked = parse_agy_output(out_text)
                error = describe_agy_error(events)
            else:
                events, invoked = parse_opencode_output(out_text)
                error = describe_event_error(events)
            if error is None and not events:
                error = "sin eventos JSONL"
                detail = (err_text or out_text).strip().splitlines()
                if detail:
                    error += f": {short(detail[-1])}"
            if error is None and proc.returncode != 0:
                error = f"{runner} salió con {proc.returncode}"
                detail = (err_text or "").strip().splitlines()
                if detail:
                    error += f": {short(detail[-1])}"
    except FileNotFoundError:
        error = f"no se encontró el CLI '{runner}' en PATH"
    except OSError as exc:
        error = f"no se pudo ejecutar {runner}: {exc}"
    finally:
        with guard.held():
            if proc is not None and not finished:
                stop_group(proc)
            shutil.rmtree(case_dir, ignore_errors=True)
    return CaseResult(case_id, group, prompt, sorted(invoked), error,
                      time.monotonic() - started)


def case_state(result: CaseResult, skill: str) -> str:
    """hit | miss | false_positive | ok | error."""
    if result.error:
        return "error"
    hit = skill in result.invoked
    if result.group == "must":
        return "hit" if hit else "miss"
    return "false_positive" if hit else "ok"


def summary_counts(results: list[CaseResult], skill: str) -> dict[str, dict[str, int]]:
    summary = {}
    for group, key in (("must", "must"), ("must-not", "must_not")):
        rows = [r for r in results if r.group == group]
        summary[key] = {
            "hits": sum(1 for r in rows if case_state(r, skill) in ("hit", "ok")),
            "total": len(rows),
        }
    return summary


RESULT_LABELS = {
    "hit": "✅ hit",
    "miss": "❌ miss",
    "false_positive": "❌ falso positivo",
    "ok": "✅ ok",
    "error": "⚠️ error",
}


def cell(text: str) -> str:
    return " ".join(str(text).split()).replace("|", "\\|")


def render_run_markdown(skill: str, model: str | None,
                        results: list[CaseResult],
                        install_warning: str | None = None,
                        runner: str = DEFAULT_RUNNER) -> str:
    generated = datetime.datetime.now().isoformat(timespec="seconds")
    lines = [
        f"# Eval run — {skill}",
        "",
        f"- Fecha: {generated}",
        f"- Runner: {runner}",
        f"- Modelo: {model or '(por defecto del CLI)'}",
        f"- Casos: {len(results)}",
        "- Mide: activación del skill, no la calidad de la respuesta.",
    ]
    if install_warning:
        lines.append(f"- Aviso: {install_warning}")
    lines += [
        "",
        "| Caso | Esperado | Observado | Resultado | Duración |",
        "|---|---|---|---|---|",
    ]
    for result in results:
        state = case_state(result, skill)
        expected = "activar" if result.group == "must" else "no activar"
        if result.error:
            observed = f"error: {result.error}"
        elif result.invoked:
            observed = ", ".join(result.invoked)
        else:
            observed = "(ninguno)"
        lines.append(
            f"| {result.case_id} · {cell(result.prompt)} | {expected} | "
            f"{cell(observed)} | {RESULT_LABELS[state]} | {result.duration:.1f}s |")
    summary = summary_counts(results, skill)
    lines += ["", "## Resumen", "",
              f"- must: {summary['must']['hits']}/{summary['must']['total']}",
              f"- must-not: {summary['must_not']['hits']}/{summary['must_not']['total']}"]
    errors = sum(1 for r in results if r.error)
    if errors:
        lines.append(f"- errores: {errors}")
    lines += ["", "Una corrida es una muestra, no un veredicto. "
                  "Repite antes de concluir.", ""]
    return "\n".join(lines)


def render_run_json(skill: str, model: str | None,
                    results: list[CaseResult],
                    install_warning: str | None = None,
                    runner: str = DEFAULT_RUNNER) -> str:
    payload = {
        "skill": skill,
        "runner": runner,
        "model": model,
        "installed": install_warning is None,
        "warning": install_warning,
        "generated_at": datetime.datetime.now().isoformat(timespec="seconds"),
        "cases": [
            {
                "id": result.case_id,
                "group": result.group,
                "prompt": result.prompt,
                "expected": "trigger" if result.group == "must" else "no_trigger",
                "observed": result.invoked,
                "result": case_state(result, skill),
                "error": result.error,
                "duration_s": round(result.duration, 2),
            }
            for result in results
        ],
        "summary": {
            **summary_counts(results, skill),
            "errors": sum(1 for r in results if r.error),
        },
    }
    return json.dumps(payload, ensure_ascii=False, indent=2) + "\n"


def unique_report_path(base: Path) -> Path:
    candidate = base
    n = 2
    while candidate.exists():
        candidate = base.with_name(f"{base.stem}-{n}{base.suffix}")
        n += 1
    return candidate


def temp_beside(path: Path) -> Path:
    return path.with_name(f".eval-kit-{uuid.uuid4().hex}.tmp")


def can_replace(real: Path, info: os.stat_result) -> bool:
    """¿Sirve temporal + os.replace para este archivo existente?"""
    if info.st_nlink > 1:   # los otros nombres se quedarían con el informe viejo
        return False
    folder = os.stat(real.parent)
    if folder.st_mode & stat.S_ISVTX and os.geteuid() not in (0, info.st_uid, folder.st_uid):
        return False        # sticky: no se puede sustituir un archivo ajeno
    probe = temp_beside(real)
    try:
        with open(probe, "xb"):
            pass
        probe.unlink()
    except OSError:
        return False
    return True


def check_destination(path: Path) -> tuple[Path, int | None, bool]:
    """Decide cómo guardar en `path` sin alterarlo; OSError si no se puede.

    Devuelve (ruta, modo o None si es nuevo, en_su_sitio). Un archivo existente se
    reemplaza o, si no se puede, se reescribe; esto exige leerlo para poder reponerlo.
    """
    path.parent.mkdir(parents=True, exist_ok=True)
    real = Path(os.path.realpath(path))
    try:
        info = os.stat(path)
    except FileNotFoundError:
        with open(real, "xb"):
            pass
        real.unlink()
        return real, None, False
    if stat.S_ISDIR(info.st_mode):
        raise IsADirectoryError(errno.EISDIR, os.strerror(errno.EISDIR), str(path))
    if not stat.S_ISREG(info.st_mode):   # abrir un FIFO sin lector bloquearía
        if not os.access(path, os.W_OK):
            raise PermissionError(errno.EACCES, os.strerror(errno.EACCES), str(path))
        return path, info.st_mode, True  # /dev/stdout no tiene ruta real si es una tubería
    os.close(os.open(path, os.O_WRONLY))   # os.replace saltaría un 0444
    if can_replace(real, info):
        return real, info.st_mode, False
    try:
        os.close(os.open(path, os.O_RDWR))
    except OSError as exc:
        raise OSError(exc.errno, "no se podría conservar el informe anterior si falla el "
                      f"guardado ({exc.strerror})", str(path)) from exc
    return real, info.st_mode, True


def overwrite(path: Path, data: bytes) -> None:
    """Reescribe un archivo en su sitio; si falla, repone el contenido anterior."""
    previous = path.read_bytes()

    def put(content: bytes) -> None:
        with open(path, "r+b") as fh:
            fh.write(content)
            fh.truncate()

    try:
        put(data)
    except BaseException:   # también Ctrl-C
        put(previous)
        raise


def save_report(path: Path, content: str) -> None:
    """Guarda el informe entero o deja intacto el anterior (OSError)."""
    data = content.encode("utf-8", "backslashreplace")
    real, mode, in_place = check_destination(path)
    if in_place:
        if stat.S_ISREG(mode):
            overwrite(real, data)
        else:
            real.write_bytes(data)
        return
    tmp = temp_beside(real)
    try:
        with open(tmp, "xb") as fh:        # no mkstemp: ignoraría umask
            if mode is not None:
                os.chmod(tmp, stat.S_IMODE(mode))
            fh.write(data)
        os.replace(tmp, real)
    except OSError as exc:
        # Solo se sabe al reemplazar: un archivo montado aparte (contenedores) da EBUSY.
        if mode is None or exc.errno != errno.EBUSY:
            raise
        overwrite(real, data)
    finally:
        tmp.unlink(missing_ok=True)


def recover_report(content: str, suffix: str) -> None:
    """Último recurso tras evaluar: carpeta temporal del sistema y, si no, stdout."""
    data = content.encode("utf-8", "backslashreplace")
    name = None
    try:
        fd, name = tempfile.mkstemp(prefix="eval-kit-informe-", suffix=suffix)
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
        print(f"Informe recuperado en {name}", file=sys.stderr)
    except OSError as exc:
        if name is not None:
            Path(name).unlink(missing_ok=True)
        print(f"ERROR: tampoco se pudo guardar en la carpeta temporal: {exc}", file=sys.stderr)
        print(data.decode("utf-8"), end="")


def installed_paths(skill: str, runner: str = DEFAULT_RUNNER) -> list[Path]:
    home = Path.home()
    cwd = Path.cwd()
    if runner == "agy":
        return [
            home / ".gemini" / "antigravity-cli" / "skills" / skill,
            home / ".gemini" / "antigravity-desktop" / "skills" / skill,
            home / ".gemini" / "antigravity" / "skills" / skill,
            cwd / ".agent" / "skills" / skill,
        ]
    return [
        home / ".claude" / "skills" / skill,
        home / ".config" / "opencode" / "skills" / skill,
        home / ".agents" / "skills" / skill,
        cwd / ".claude" / "skills" / skill,
        cwd / ".opencode" / "skills" / skill,
        cwd / ".agents" / "skills" / skill,
    ]


def is_installed(skill: str, runner: str = DEFAULT_RUNNER) -> bool:
    return any(path.exists() for path in installed_paths(skill, runner))


def timeout_seconds(value: str) -> float:
    try:
        seconds = float(value)
    except ValueError:
        seconds = math.nan
    if not 0 < seconds <= MAX_RUN_TIMEOUT:   # nan e inf también caen aquí
        raise argparse.ArgumentTypeError(
            f"debe ser un número de segundos mayor que 0 y hasta {MAX_RUN_TIMEOUT:g}")
    return seconds


def cmd_run(root: Path, skill: str, model: str | None, which: str, timeout: float,
            out: str | None, dry_run: bool, json_out: bool,
            fail_on_miss: bool, runner: str = DEFAULT_RUNNER) -> int:
    sdir = root / "evals" / skill
    if not sdir.is_dir():
        print(f"ERROR: no existen evals para '{skill}' en {sdir}", file=sys.stderr)
        return 2
    triggers = sdir / "triggers.yaml"
    rep = Report()
    data = None
    if not triggers.is_file():
        rep.err("falta triggers.yaml")
    else:
        data = load_triggers(triggers, rep)
    if rep.errors:
        for line in rep.errors:
            print(f"ERROR: {line}", file=sys.stderr)
        return 2
    data = data or {}

    cases: list[tuple[str, str, str]] = []
    if which in ("all", "must"):
        for i, prompt in enumerate(phrases(data.get("must_trigger")), 1):
            cases.append((f"D{i}", "must", prompt))
    if which in ("all", "must-not"):
        for i, prompt in enumerate(phrases(data.get("must_not_trigger")), 1):
            cases.append((f"N{i}", "must-not", prompt))
    if not cases:
        print(f"ERROR: no hay casos '{which}' en evals/{skill}/triggers.yaml",
              file=sys.stderr)
        return 2

    installed = is_installed(skill, runner)
    install_warning = None
    if not installed:
        if runner == "agy":
            install_warning = (
                f"'{skill}' no está instalado en ~/.gemini/antigravity-cli/skills "
                "ni en .agent/skills; corre ./install.sh antes de interpretar los misses.")
        else:
            install_warning = (
                f"'{skill}' no está instalado en ~/.claude/skills ni en las rutas de "
                "OpenCode; corre ./install.sh antes de interpretar los misses.")
        print(f"AVISO: {install_warning}", file=sys.stderr)

    if dry_run:
        print(f"Dry-run: {len(cases)} caso(s) de evals/{skill}/triggers.yaml; "
              "cada caso usa un cwd temporal (mktemp -d).")
        for case_id, group, prompt in cases:
            print(f"[{case_id} {group}] {shlex.join(run_command(prompt, model, runner, timeout))}")
        return 0

    def destination() -> Path:
        if out:
            return Path(out)
        stamp = datetime.datetime.now().strftime("%Y-%m-%d-%H%M%S")
        return unique_report_path(sdir / "runs" / f"{stamp}.md")

    to_stdout = out == "-" or (json_out and not out)
    if not to_stdout:   # antes de gastar una sola llamada al modelo
        try:
            check_destination(destination())
        except OSError as exc:
            what = "--out" if out else f"evals/{skill}/runs/"
            print(f"ERROR: {what} no se puede escribir: {exc}", file=sys.stderr)
            return 2

    guard = SignalGuard()
    try:
        with guard.installed():
            results = [run_case(guard, skill, case_id, group, prompt, model, timeout, runner)
                       for case_id, group, prompt in cases]
    except Interrupted as exc:
        print(f"Interrumpido por {signal.Signals(exc.signum).name}: CLI terminado; "
              "no se guardan resultados.", file=sys.stderr)
        return 128 + exc.signum

    content = render_run_json(skill, model, results, install_warning, runner) if json_out \
        else render_run_markdown(skill, model, results, install_warning, runner)
    if to_stdout:
        print(content, end="")
    else:
        try:
            path = destination()
            save_report(path, content)
        except OSError as exc:
            print(f"ERROR: no se pudo guardar el informe: {exc}", file=sys.stderr)
            recover_report(content, ".json" if json_out else ".md")
            return 2
        print(f"Resultados guardados en {path}")

    if all(result.error for result in results):
        if runner == "agy":
            hint = "Verifica 'agy -p \"hola\" --output-format stream-json' y vuelve a intentar."
        else:
            hint = "Verifica 'opencode run --model <proveedor/modelo>' y vuelve a intentar."
        print("ERROR: todos los casos fallaron como error (CLI, auth, región o "
              f"modelo). {hint}", file=sys.stderr)
        return 2
    if fail_on_miss and any(case_state(r, skill) in ("miss", "false_positive", "error")
                            for r in results):
        return 1
    return 0


# --------------------------------------------------------------------------- CLI
def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawTextHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    v = sub.add_parser("validate", help="valida estructura, conteos y duplicados de evals/")
    v.add_argument("--root", type=Path, default=ROOT,
                   help="raíz del repo a validar (por defecto este repo)")
    v.add_argument("--strict", action="store_true",
                   help="trata prompts.md ausente como ERROR")

    s = sub.add_parser("sheet", help="imprime la hoja de ejecución de un skill")
    s.add_argument("skill", help="nombre del skill (carpeta dentro de evals/)")
    s.add_argument("--root", type=Path, default=ROOT,
                   help="raíz del repo (por defecto este repo)")

    lst = sub.add_parser("list", help="lista los skills que tienen evals")
    lst.add_argument("--root", type=Path, default=ROOT,
                     help="raíz del repo (por defecto este repo)")

    r = sub.add_parser("run", help="circuito 1: ejecuta los casos con opencode o agy")
    r.add_argument("skill", help="nombre del skill (carpeta dentro de evals/)")
    r.add_argument("--runner", choices=RUNNERS, default=DEFAULT_RUNNER,
                   help=f"CLI del agente que ejecuta los casos (por defecto {DEFAULT_RUNNER})")
    r.add_argument("--model", help="modelo que se pasa al runner")
    r.add_argument("--case", dest="case_filter", choices=("all", "must", "must-not"),
                   default="all", help="qué casos ejecutar (por defecto all)")
    r.add_argument("--timeout", type=timeout_seconds, default=DEFAULT_RUN_TIMEOUT,
                   help=f"segundos por caso (por defecto {DEFAULT_RUN_TIMEOUT:g})")
    r.add_argument("--out", help="ruta del reporte; '-' para stdout; por defecto "
                                 "evals/<skill>/runs/<fecha>.md")
    r.add_argument("--dry-run", action="store_true",
                   help="imprime los comandos sin ejecutarlos")
    r.add_argument("--json", action="store_true",
                   help="emite JSON en vez de Markdown (stdout si no hay --out)")
    r.add_argument("--fail-on-miss", action="store_true",
                   help="exit 1 si un caso must falla o un must-not se dispara")
    r.add_argument("--root", type=Path, default=ROOT,
                   help="raíz del repo (por defecto este repo)")

    args = ap.parse_args(argv)
    root = args.root.resolve()
    if args.cmd == "validate":
        return cmd_validate(root, args.strict)
    if args.cmd == "sheet":
        return cmd_sheet(root, args.skill)
    if args.cmd == "run":
        return cmd_run(root, args.skill, args.model, args.case_filter, args.timeout,
                       args.out, args.dry_run, args.json, args.fail_on_miss, args.runner)
    return cmd_list(root)


if __name__ == "__main__":
    sys.exit(main())
