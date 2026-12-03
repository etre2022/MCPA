"""Run the standalone SEAL and DPAM fault-injection examples with ModelSim."""

import re
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CASES = (
    ("seal.f", "tb_seal_fi", "SEAL_FI_PASS cases=6"),
    ("dpam.f", "tb_dpam_fi", "DPAM_FI_PASS substitutions=3"),
)


def run(args, cwd, expected=None):
    result = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, errors="replace",
                            timeout=120)
    lines = [line.removeprefix("# ").strip() for line in result.stdout.splitlines()]
    failed = any(re.match(r"\*\*\s+(?:Fatal|Error):", line, re.I) for line in lines)
    if result.returncode or failed or (expected and expected not in lines):
        sys.stderr.write(result.stdout)
        raise RuntimeError(f"{args[0]} failed (exit {result.returncode}, expected {expected!r})")
    if expected:
        print(expected, flush=True)


def main():
    with tempfile.TemporaryDirectory(prefix="mcpa_fi_") as tmp:
        scratch = Path(tmp)
        run(["vlib", "work"], scratch)
        for filelist, top, expected in CASES:
            run(["vlog", "-work", str(scratch / "work"), "-sv", "-f", filelist,
                 f"Fault_Injection/{top}.sv"], ROOT)
            run(["vsim", "-c", "work." + top, "-do",
                 "onerror {quit -f -code 1}; run -all; quit -f"], scratch, expected)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.TimeoutExpired, RuntimeError) as exc:
        sys.exit(f"Fault injection check failed: {exc}")
