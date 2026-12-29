#!/usr/bin/env bash
# Tests de la configuración de verificación: que verify-pipeline.conf y CI no dejen fuera
# ninguna suite ni control, y que el workflow conserve permisos mínimos.
# Ejecución: bash tests/ci_config_test.sh (sin red; requiere python3 con PyYAML).
# CI_CONFIG_ROOT permite apuntar a otra copia del repo.
set -uo pipefail

ROOT="${CI_CONFIG_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

python3 -I - "$ROOT" <<'PY'
import os
import pathlib
import re
import subprocess
import sys
import tempfile

import yaml

root = pathlib.Path(sys.argv[1])
passed = failed = 0


def check(desc, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        print(f"FAIL: {desc}" + (f" ({detail})" if detail else ""))


suites = {f"bash tests/{p.name}" for p in (root / "tests").glob("*_test.sh")}
lines = [line.split("|", 2) for line in (root / "verify-pipeline.conf").read_text().splitlines()
         if line.strip() and not line.lstrip().startswith("#")]
commands = [parts[2].strip() for parts in lines]
check("hay suites que comprobar", len(suites) > 0)
missing = sorted(suites - set(commands))
check("verify-pipeline.conf corre todas las suites", not missing, ", ".join(missing))
extra = sorted(c for c in commands if c.startswith("bash tests/") and c not in suites)
check("verify-pipeline.conf no nombra suites inexistentes", not extra, ", ".join(extra))
check("verify-pipeline.conf sin comandos repetidos", len(commands) == len(set(commands)))

workflow = yaml.safe_load((root / ".github/workflows/skills-health.yml").read_text())
validate, stale = workflow["jobs"]["validate"], workflow["jobs"]["stale-report"]
script = "\n".join(step.get("run", "") for step in validate["steps"])
for gate in ("python3 scripts/toolkit.py validate", "python3 scripts/skill_lint.py",
             "python3 scripts/eval_kit.py validate --strict", "bash -n install.sh",
             "python3 scripts/toolkit.py catalog --check"):
    check(f"CI corre: {gate}", gate in script)
    check(f"verify-pipeline.conf corre: {gate}", gate in commands)


def loop_problems(run):
    """Ejecuta el paso con `bash -e`, como GitHub, sobre suites artificiales."""
    problems = []
    names = ["a_test.sh", "b_test.sh", "c_test.sh"]
    for case, broken in (("todas verdes", None), ("falla la primera", "a_test.sh"),
                         ("falla la última", "c_test.sh")):
        with tempfile.TemporaryDirectory() as tmp:
            work = pathlib.Path(tmp)
            (work / "tests").mkdir()
            (work / "home").mkdir()
            for name in names:
                (work / "tests" / name).write_text(
                    f'echo {name} >> "$HOME/ran"\nexit {3 if name == broken else 0}\n')
            (work / "step.sh").write_text(run)
            try:
                code = subprocess.run(
                    ["bash", "-e", str(work / "step.sh")], cwd=work, timeout=30,
                    env={"PATH": os.environ["PATH"], "HOME": str(work / "home"), "TMPDIR": tmp},
                    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL).returncode
            except subprocess.TimeoutExpired:
                problems.append(f"{case}: no termina")
                continue
            log = work / "home" / "ran"
            ran = log.read_text().split() if log.exists() else []
            if ran != names:
                problems.append(f"{case}: ejecutó {ran}")
            if (code != 0) != (broken is not None):
                problems.append(f"{case}: sale {code}")
    return problems


loops = [step for step in validate["steps"] if "tests/*_test.sh" in step.get("run", "")]
check("CI tiene un solo paso que recorre tests/*_test.sh", len(loops) == 1, str(len(loops)))
loop = loops[0] if loops else {}
problems = loop_problems(loop.get("run", ""))
check("CI ejecuta todas las suites y falla si falla una", not problems, "; ".join(problems))
check("los fallos de las suites no se toleran con continue-on-error",
      "continue-on-error" not in loop and "continue-on-error" not in validate)
check("ninguna condición omite el paso de las suites",
      loop.get("if") in (None, "${{ !cancelled() }}") and "if" not in validate, str(loop.get("if")))
# La comprobación anterior debe rechazar estas roturas del paso real.
for desc, old, new in (("echo en lugar de bash", 'bash "$t"', 'echo "$t"'),
                       ("fallo tragado", "|| fail=1", "|| true"),
                       ("parada en el primer fallo", "|| fail=1", "|| exit 1")):
    mutant = loop.get("run", "").replace(old, new)
    check(f"mutante «{desc}»: cambia el paso", mutant != loop.get("run", ""))
    check(f"mutante «{desc}»: se rechaza", bool(loop_problems(mutant)))
check("el job que ejecuta tests no tiene permisos de escritura",
      workflow.get("permissions") == {"contents": "read"}
      and "write" not in str(validate.get("permissions", "")))
check("solo stale-report puede escribir issues",
      stale.get("permissions") == {"contents": "read", "issues": "write"})
check("el informe mensual no depende de que pasen los tests", "needs" not in stale)
uses = [s["uses"] for job in workflow["jobs"].values() for s in job["steps"] if "uses" in s]
loose = [u for u in uses if not re.fullmatch(r"[\w.-]+/[\w./-]+@[0-9a-f]{40}", u)]
check("acciones fijadas por SHA", bool(uses) and not loose, ", ".join(loose))
ecosystems = {u["package-ecosystem"]
              for u in yaml.safe_load((root / ".github/dependabot.yml").read_text())["updates"]}
check("Dependabot actualiza submódulos y acciones", {"gitsubmodule", "github-actions"} <= ecosystems)

print(f"ci_config_test: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
PY
