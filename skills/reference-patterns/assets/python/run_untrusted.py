"""
Run model-generated Python in a separate process.

Covers: deadline, memory limit (Linux), environment without secrets, temporary folder.
Does not cover: network, reading the user's files, or a determined attacker.
Hostile code needs a container or a virtual machine.

Adapted from karpathy/nanochat, nanochat/execution.py.
Copyright (c) 2025 Andrej Karpathy. MIT License, see ../THIRD_PARTY_NOTICES.md.
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
from dataclasses import dataclass
from typing import Literal

Outcome = Literal["ok", "error", "timeout"]

_LIMITS = """
import sys
if sys.platform.startswith("linux"):
    import resource
    resource.setrlimit(resource.RLIMIT_AS, ({memory}, {memory}))
"""


@dataclass(frozen=True)
class Result:
    outcome: Outcome
    stdout: str = ""
    error: str = ""


def run_untrusted(code: str, *, timeout: float = 5.0, memory: int = 256 * 1024 * 1024) -> Result:
    program = _LIMITS.format(memory=memory) + f"\nexec(compile({code!r}, '<llm>', 'exec'), {{'__name__': '__main__'}})\n"
    with tempfile.TemporaryDirectory() as tmp:
        try:
            p = subprocess.run(
                [sys.executable, "-I", "-c", program],
                cwd=tmp,
                env={"PATH": "/usr/bin:/bin"},
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            return Result("timeout", error=f"exceeded {timeout} s")
    if p.returncode == 0:
        return Result("ok", stdout=p.stdout)
    # The last traceback line names the exception.
    return Result("error", stdout=p.stdout, error=(p.stderr.strip().splitlines() or ["no detail"])[-1])
