"""Replay both native traces: python native.py /path/to/cangjie_runtime."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
REV = "1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef"
SOURCE = "stdlib/libs/std/core/iterator.cj"


def pinned(checkout):
    lines = subprocess.check_output(
        ["git", "-C", checkout, "show", f"{REV}:{SOURCE}"], text=True
    ).splitlines(keepends=True)
    # Lines 37–67 and 484–487, including the factory's annotation.
    return "".join(lines[36:67]), "".join(lines[483:487])


def duplicate(class_src):
    site = "            if (predicate(value)) {\n"
    if class_src.count(site) != 1:
        raise ValueError("expected exactly one predicate guard in FilterIterator")
    return class_src.replace(site, "            predicate(value)\n" + site)


def run_native(work, class_src, factory_src, mutant=False):
    """Compile the supplied class unchanged; mutant selects the expected trace."""
    work = Path(work).resolve()
    name = "mutant" if mutant else "original"
    src = work / f"{name}.cj"
    exe = work / name
    factory = factory_src.replace("func filter(", "func sourceFilter(", 1)
    src.write_text(class_src + "\nextend<T> Iterator<T> {\n" + factory + "}\n\n"
                   + (HERE / "native.cj").read_text())
    subprocess.run([os.environ.get("CJC", "cjc"), "--int-overflow", "throwing", src, "-o", exe],
                   cwd=work, check=True, timeout=60)
    trace = subprocess.check_output([exe], cwd=work, text=True, timeout=10)
    check_trace(trace, mutant)
    return trace


def check_trace(trace, mutant):
    expected = ("initial 0\nSome(1) 4\nSome(3) 8\nNone 10\nNone 10\nNone 0\n" if mutant else
                "initial 0\nSome(1) 2\nSome(3) 4\nNone 5\nNone 5\nNone 0\n")
    if trace != expected:
        raise AssertionError(f"{'mutant' if mutant else 'original'}: expected {expected!r}, got {trace!r}")


if __name__ == "__main__":
    cls, factory = pinned(sys.argv[1])
    with tempfile.TemporaryDirectory() as work:
        print(run_native(work, cls, factory), end="")
        print(run_native(work, duplicate(cls), factory, mutant=True), end="")
