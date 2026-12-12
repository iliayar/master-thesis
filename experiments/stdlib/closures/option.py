from pathlib import Path
import re
import subprocess


HERE = Path(__file__).resolve().parent
REV = "1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef"


def erased() -> str:
    # Fixture-specific, not a parser. Check the actual invocation and ghost
    # arguments together before removing each wrapper, including nested calls.
    src = (HERE / "option.cj").read_text()
    for call, evidence in [
        ("transform(v)", "n = owner.calls"),
        ("predicate(v)", "n = owner.calls"),
        ("absent.map(c.count)", "owner = c, input = 7, output = 7"),
        ("present.map(c.count)", "owner = c, input = 7, output = 7"),
        ("absent.filter(positive)", "owner = c, input = 7, keep = true"),
        ("zero.filter(positive)", "owner = c, input = 0, keep = false"),
        ("present.filter(positive)", "owner = c, input = 7, keep = true"),
    ]:
        wrapper = f"@CallProof[given {evidence}]({call})"
        if src.count(wrapper) != 1:
            raise ValueError(f"missing or ambiguous Option evidence: {wrapper}")
        src = src.replace(wrapper, call)
    src = re.sub(r"    @ClosureContracts\[.*?\]\]\n", "", src, flags=re.S)
    src = re.sub(r"^//.*\n|^ *@(?:Given|Requires|Ensures)\[.*\]\n|^ *@Decreases\n", "", src, flags=re.M)
    return re.sub(r"@Closure\[.*\]\((\{.*\})\)", r"\1", src)


# Negative runtime witnesses only. Neither handler is used to discharge a
# verification condition or to justify a call in the exception-free profile.
HARNESS = '''
main() {
    exerciseOption()
    println("map None/Some: 0/1; filter None/drop/keep: 1/2/3 cumulative calls")
    let absent: Option<Int64> = None
    let present: Option<Int64> = Some(7)
    let c = Counter()
    c.calls = Int64.Max
    let skipped = absent.map(c.count)
    check(skipped.isNone() && c.calls == Int64.Max, "None at upper bound")
    try { skipped.getOrThrow() } catch (_: NoneValueException) { println("NoneValueException") }
    try { present.map(c.count); () } catch (_: OverflowException) { println("OverflowException") }
}
'''


def cases(checkout: Path) -> tuple[str, list[str], list[tuple[str, str, str, str]]]:
    lines = subprocess.check_output(
        ["git", "-C", checkout, "show", f"{REV}:stdlib/libs/std/core/option.cj"], text=True
    ).splitlines(keepends=True)
    methods = "".join(lines[17:25] + lines[44:52] + lines[60:74])
    selected = "".join(lines[:8] + lines[10:14]) + methods + "}\n\n"
    src = erased()
    if not src.startswith(selected):
        raise ValueError("erased Option declarations differ from the pinned source")
    client = src[len(selected):]
    core = (HERE.parent / "core-client.cj").read_text().split("\n", 1)[1]
    prefix = core.split("    var missing =", 1)[0].replace("main()", "func exerciseOption()")
    if not client.startswith(prefix):
        raise ValueError("erased Counter or map client differs from core-client.cj")

    # Reuse the SDK enum. As in ../replay.py, omit std.core's @Frozen marker
    # on local extensions and rename declarations and calls to avoid collisions.
    native = ("".join(lines[:8]) + "extend<T> Option<T> {\n" + methods.replace("    @Frozen\n", "")
              + "}\n\n" + client + HARNESS)
    for name in ("getOrThrow", "isNone", "map", "filter"):
        alias = "source" + name[0].upper() + name[1:]
        native = native.replace(f"func {name}", f"func {alias}").replace(f".{name}(", f".{alias}(")

    expected = ["map None/Some: 0/1; filter None/drop/keep: 1/2/3 cumulative calls",
                "NoneValueException", "OverflowException"]
    mutations = [
        ("option-stronger-provider", "requires acc(self.calls)",
         "requires x > 0 && acc(self.calls)", "call.precondition"),
        ("option-count-overflow", "self.calls < 9223372036854775807",
         "self.calls <= 9223372036854775807", "assert.failed"),
        ("option-stale-invocation-snapshot", "output, owner.calls)",
         "output, 0)", "call.precondition"),
        ("option-none-extraction", "getOrThrow(mapped)", "getOrThrow(skipped)", "call.precondition"),
        ("option-some-without-access", "mapOption(None(), Count(c)",
         "mapOption(Some(7), Count(c)", "call.precondition"),
        ("option-unrelated-capture", "f.bound == owner && input == output",
         "input == output", "call.precondition"),
        ("option-lost-filter-payload", "if (accept) { r := Some(v) }",
         "if (accept) { r := None() }", "postcondition.violated"),
    ]
    return native, expected, mutations
