"""Run with CJC (or cjc on PATH). Pass the cangjie_runtime checkout as argv[1].
Compiles the original method bodies, not handwritten Cangjie reimplementations.
For the two separate hand proofs, run Silicon on option.vpr and reverse.vpr.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
REV = "1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef"


def source(checkout, path):
    return subprocess.check_output(["git", "-C", checkout, "show", f"{REV}:stdlib/libs/std/{path}"],
                                   text=True).splitlines(keepends=True)


def replay(checkout, work):
    option = source(checkout, "core/option.cj")
    linked = source(checkout, "collection/linked_list.cj")
    # Use built-in Option cases. Rename only the two extension methods to
    # avoid collisions with the installed SDK; their match bodies are intact.
    get = "".join(option[18:24]).replace("func getOrThrow(", "func sourceGetOrThrow(")
    flatten = "".join(option[131:139]).replace("func flatten(", "func sourceFlatten(")
    # LinkedListNode unchanged; for LinkedList omit unrelated methods and the
    # Collection conformance they implement. Keep the actual fields and methods.
    fragments = [*option[:7], "\nextend<T> Option<T> {\n", get, "}\n", flatten,
                 *linked[10:108], "\npublic class LinkedList<T> {\n", *linked[110:116],
                 *linked[138:143], *linked[162:180], *linked[193:205], *linked[576:587], "}\n",
                 (HERE / "client.cj").read_text()]
    src = work / "trial.cj"
    src.write_text("".join(fragments))
    exe = work / "trial"
    subprocess.run([os.environ.get("CJC", "cjc"), "--int-overflow", "throwing", src, "-o", exe],
                   cwd=work, check=True, timeout=60)
    subprocess.run([exe], cwd=work, check=True, timeout=10)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        replay(Path(sys.argv[1]).resolve(), Path(work))
