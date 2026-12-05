"""With cjc on PATH (or set CJC): python3 experiments/stdlib/filter/formal.py

Compile the erasing macros and run the annotated original and duplicate-call
mutant. This checks native observations, NOT the truth of proof annotations.
"""
import os
from pathlib import Path
import subprocess
import tempfile

from native import check_trace, duplicate


EXAMPLE = Path(__file__).resolve().parents[3] / "cangjie" / "filter_trial"


def run(work):
    cjc = os.environ.get("CJC", "cjc")
    macros = work / "macros"
    macros.mkdir()
    subprocess.run([cjc, "--compile-macro", "-Woff", "unused", EXAMPLE / "formal.cj", "-o", macros],
                   cwd=work, check=True, timeout=60)
    source = (EXAMPLE / "filter.cj").read_text()
    for name, body in (("original", source), ("duplicate", duplicate(source))):
        src, exe = work / f"{name}.cj", work / name
        src.write_text(body)
        subprocess.run([cjc, "--import-path", macros, f"-L{macros}", "--int-overflow", "throwing",
                        src, "-o", exe], cwd=work, check=True, timeout=60)
        trace = subprocess.check_output([exe], cwd=work, text=True, timeout=10)
        check_trace(trace, name == "duplicate")
        print(f"{name}: {' | '.join(trace.splitlines())}", flush=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        run(Path(tmp))
