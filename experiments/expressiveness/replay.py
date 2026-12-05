"""Run with cjc, java, z3 on PATH and VIPER_JAR set (or set CJC, JAVA, Z3).
This compares hand translations and explicit contracts, not an automatic frontend.
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def replace_once(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f"fixture no longer has a unique {before!r}")
    return text.replace(before, after)


def check_in(tmp):
    def run(args):
        return subprocess.run(args, cwd=tmp, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              text=True, timeout=60)

    def native(name, source, expected):
        src = tmp / f"{name}.cj"
        src.write_text(source)
        built = run([os.getenv("CJC", "cjc"), "--int-overflow", "throwing", src, "-o", tmp / name])
        if built.returncode:
            raise RuntimeError(built.stdout)
        p = run([tmp / name])
        if p.returncode or p.stdout.splitlines() != expected:
            raise RuntimeError(f"{name}: {p.stdout}")
        print(name, *expected, sep=" | ", flush=True)

    jar = Path(os.environ["VIPER_JAR"]).resolve(strict=True)
    z3 = os.environ.get("Z3") or shutil.which("z3")
    if not z3:
        raise ValueError("set Z3 or put z3 on PATH")

    def verify(name, source, failure=None):
        src = tmp / f"{name}.vpr"
        src.write_text(source)
        p = run([os.getenv("JAVA", "java"), "-Xss32m", "-XX:ActiveProcessorCount=2", "-cp", jar,
                 "viper.silicon.SiliconRunner", "--z3Exe", z3, src])
        if failure is None:
            ok = p.returncode == 0 and "Silicon finished verification successfully" in p.stdout
        else:
            ok = p.returncode == 1 and "Silicon found" in p.stdout and failure in p.stdout
        if not ok:
            raise RuntimeError(f"{name}, exit {p.returncode}:\n{p.stdout[-5000:]}")
        print(f"{name}: {failure or 'verified'}", flush=True)

    sqrt = (HERE / "isqrt.vpr").read_text()
    native("isqrt", (HERE / "isqrt.cj").read_text(), ["isqrt: 10 cases passed"])
    verify("floor-root", sqrt)
    verify("floor-root-strict-comparison", replace_once(sqrt, "if (square <= target)", "if (square < target)"),
           "invariant.not.preserved")

    queue = (HERE / "queue.cj").read_text()
    native("queue", queue, ["Empty", "Item(1)", "Item(2)", "Item(2)", "Item(3)", "Item(4)", "Empty"])
    native("queue-no-reverse", replace_once(queue, "front = reverseOnto(back, End)", "front = back"),
           ["Empty", "Item(2)", "Item(2)", "Item(1)", "Item(4)", "Item(3)", "Empty"])

    full = (HERE / "queue.vpr").read_text()
    wrong = replace_once(full, "moved := reverseOnto(q.back, null)", "moved := q.back")
    verify("fifo-model", full)
    verify("fifo-model-no-reverse", wrong, "postcondition.violated")

    # Separate theorem, NOT an acceptance fallback: check the same wrong bodies
    # for ownership and scalar safety only. No sequence types or observers remain.
    fields, rest = wrong.split("// Proposed model expressions:")
    _, methods = rest.split("method makeQueue()", 1)
    library, _ = methods.split("// A client uses no fields")
    shape = fields + "method makeQueue()" + library
    shape = replace_once(shape, "ensures owned(r) && forward(r) == old(backward(xs) ++ forward(accList))",
                         "ensures owned(r)")
    lines = []
    for line in shape.splitlines():
        if "items(q)" not in line:
            lines.append(line)
        elif "ensures queue(q) &&" in line:
            lines.append("  ensures queue(q)")
    verify("ownership-only-no-reverse", "\n".join(lines))

    # Export only the verified public signatures, no representation, equations,
    # or bodies. This job checks the *client*, never the queue implementation.
    interface = ["predicate queue(q: Ref)", "function items(q: Ref): Seq[Int]\n  requires queue(q)"]
    for name in ("makeQueue", "push", "pop"):
        signature = full.split("method " + name + "(")[1].split("\n{", 1)[0]
        interface.append("method " + name + "(" + signature)
    client = "method fifoClient(" + full.split("method fifoClient(")[1]
    verify("client-opaque-exports", "\n\n".join([*interface, client]))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        check_in(Path(work))
