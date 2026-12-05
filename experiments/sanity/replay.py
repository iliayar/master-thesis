"""Manual lowering experiment, not a Cangjie translator or a proof cache.

Set VIPER_JAR; put cjc, java and z3 on PATH (or set CJC, JAVA, Z3).
Run: python3 experiments/sanity/replay.py
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def change(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f"expected one fixture occurrence of {before!r}")
    return text.replace(before, after)


def run(tmp):
    jar = Path(os.environ["VIPER_JAR"]).resolve(strict=True)
    java = os.environ.get("JAVA", "java")
    z3 = os.environ.get("Z3") or shutil.which("z3")
    if not z3:
        raise ValueError("set Z3 or put z3 on PATH")
    cjc = os.environ.get("CJC", "cjc")

    def native(name, source, expected):
        src = tmp / f"{name}.cj"
        src.write_text(source)
        exe = tmp / name
        subprocess.run([cjc, "--int-overflow", "throwing", str(src), "-o", str(exe)],
                       cwd=tmp, check=True, timeout=60)
        actual = subprocess.check_output([exe], cwd=tmp, text=True, timeout=10).splitlines()
        if actual != expected:
            raise ValueError((name, actual))
        print(name, *actual, flush=True)

    def silicon(name, program, failure=None, *, options=()):
        src = tmp / f"{name}.vpr"
        src.write_text(program)
        cmd = [java, "-XX:ActiveProcessorCount=2", "-cp", str(jar), "viper.silicon.SiliconRunner",
               "--z3Exe", z3, *options, str(src)]
        p = subprocess.run(cmd, cwd=tmp, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=60)
        passed = "Silicon finished verification successfully" in p.stdout and p.returncode == 0
        expected_error = failure and "Silicon found" in p.stdout and failure in p.stdout
        if not (passed if failure is None else not passed and expected_error):
            raise RuntimeError(f"{name}, exit {p.returncode}:\n{p.stdout[-4500:]}")
        print(name, "verified" if passed else "rejected: " + failure, flush=True)

    source = (HERE / "advance.cj").read_text()
    correct = ["true", "0", "true", "3", "2147483647"]
    native("source-v0", source, correct)
    new_source = change(source, "    while (c.n < limit) {\n        c.n += 1\n    }", "    c.n = limit")
    new_source = change(new_source, "ensures acc(c.n) && c.n >= limit", "ensures acc(c.n) && c.n == limit")
    native("source-v1", new_source, correct)
    native("source-broken", change(new_source, "    c.n = limit", "    c.n = 0"), ["true", "0", "false", "0", "0"])

    old = (HERE / "advance.vpr").read_text()
    prefix, mid = old.split("method advance(")
    callee, client = mid.split("method fromZero(")
    view, _ = callee.split("\n{", 1)
    client = "method fromZero(" + client
    # The only candidate edit in the first attempt is a weaker loop invariant.
    silicon("v0-unrepaired", change(old, " && c.Cell_n < limit\n", "\n"), "assert.failed")
    silicon("v0-repaired", old)

    # v1 takes the same inputs and returns an exact value. Its implementation
    # and old view are checked without relying on or even loading the client.
    new_view = change(view, "c.Cell_n >= limit", "c.Cell_n == limit")
    new_impl = "method advance_new(" + new_view + "\n{\n  c.Cell_n := limit\n}\n\n"
    bridge = "method advance(" + view + "\n{\n  advance_new(c, limit)\n}\n\n"
    upgrade = prefix + new_impl + bridge
    silicon("v1-body-and-bridge", upgrade)
    silicon("v1-cold-with-old-client", upgrade + client)

    # v2 tightens only the input: the body is fine, an old call at zero is not.
    strict = change(new_impl, "0 <= c.Cell_n", "0 < c.Cell_n")
    silicon("v2-body", prefix + strict)
    silicon("v2-bridge", prefix + strict + bridge, "call.precondition")
    direct = change(strict, "method advance_new(", "method advance(")
    silicon("v2-recheck-client", prefix + direct + client, "call.precondition")

    # A missing non-trusted body is an incomplete translation, not a proof.
    broken = change(new_impl, "c.Cell_n := limit", "c.Cell_n := 0")
    silicon("broken-current-body", prefix + broken + bridge + client, "postcondition.violated")
    declaration_only = "method advance_new(" + new_view + "\n\n"
    silicon("omitted-body-backend-only", prefix + declaration_only + bridge + client)
    # Do not call that last green result package verification. Its advance_new
    # is abstract, although the source to which it is being compared is concrete.

    native("source-filters", (HERE / "source-edges.cj").read_text(),
           ["wrapping: guards=3 bodies=1 lastBody=2147483648", "throwing: OverflowException guards=2 bodies=0"])
    silicon("ghost-borrow-ok", (HERE / "ghost-borrow-ok.vpr").read_text())
    silicon("borrow-last-fraction", (HERE / "ghost-borrow-reject.vpr").read_text(), "assert.failed")
    cycle = (HERE / "ghost-cycle.vpr").read_text()
    silicon("cycle", cycle, "decreasing(2 * n + 1")
    silicon("cycle-without-termination-control", cycle, options=("--disableTerminationPlugin",))
    measure = (HERE / "ghost-measure-domain.vpr").read_text()
    silicon("measure-edge-only", measure)
    silicon("measure-source-entry-rule", change(measure, "  if (0 <= n)", "  assert 0 <= n\n  if (0 <= n)"),
            "assert.failed")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        run(Path(work))
