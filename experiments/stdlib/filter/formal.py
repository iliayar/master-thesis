"""With cjc on PATH (or set CJC): python3 experiments/stdlib/filter/formal.py

Erase proof annotations and run the annotated original and duplicate-call
mutant. This checks native observations, NOT the truth of proof annotations.
"""
import os
from pathlib import Path
import subprocess
import tempfile

from native import check_trace, duplicate


ROOT = Path(__file__).resolve().parents[3]


def run(work):
    cjc = os.environ.get("CJC", "cjc")
    source = subprocess.check_output(
        ["make", "-s", "-C", ROOT / "prototype", "erase-annotations",
         f"INPUT={ROOT / 'cangjie/filter_trial/filter.cj'}"], text=True, timeout=60)
    for name, body in (("original", source), ("duplicate", duplicate(source))):
        src, exe = work / f"{name}.cj", work / name
        src.write_text(body)
        subprocess.run([cjc, "--int-overflow", "throwing",
                        src, "-o", exe], cwd=work, check=True, timeout=60)
        trace = subprocess.check_output([exe], cwd=work, text=True, timeout=10)
        check_trace(trace, name == "duplicate")
        print(f"{name}: {' | '.join(trace.splitlines())}", flush=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        run(Path(tmp))
