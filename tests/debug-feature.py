"""Check compiled assertion modes, including reuse of each mode's FASL cache."""
import os
from pathlib import Path
import shlex
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "debug-feature"
OUT.mkdir(parents=True, exist_ok=True)
for index, enabled in enumerate((True, False, True, False)):
    mode = "enabled" if enabled else "disabled"
    env = dict(os.environ)
    env["ASDF_OUTPUT_TRANSLATIONS"] = (
        f'(:output-translations (t ("{OUT / mode}/" :implementation)) '
        ':ignore-inherited-configuration)'
    )
    feature = "(pushnew :lui-debug *features*)" if enabled else (
        "(setf *features* (remove :lui-debug *features*))"
    )
    command = shlex.split(os.environ.get("SBCL", "sbcl")) + [
        "--noinform", "--non-interactive", "--eval", feature,
        "--load", "tests/debug-feature.lisp",
    ]
    log = OUT / f"{index}-{mode}.log"
    with log.open("w") as stream:
        result = subprocess.run(command, cwd=ROOT, env=env, stdout=stream,
                                stderr=subprocess.STDOUT, check=False)
    if result.returncode:
        raise SystemExit(f"{mode} build failed; see {log}")
    assert f"DEBUG-FEATURE {mode} PASS" in log.read_text()
    print(f"debug-feature {mode}: PASS ({'fresh' if index < 2 else 'cached'})", flush=True)
