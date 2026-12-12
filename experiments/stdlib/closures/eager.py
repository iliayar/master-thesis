"""Array.any: compare pinned members, run the erased client against SDK std.core."""

from pathlib import Path
import re
import subprocess


REV = "1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef"
ARRAY = "stdlib/libs/std/core/array.cj"


def erase_call(source: str, evidence: str, call: str) -> str:
    wrapped = f"@CallProof[given {evidence}]({call})"
    if source.count(wrapped) != 1:
        raise ValueError(f"expected exactly one {wrapped}")
    return source.replace(wrapped, call)


def cases(checkout: Path) -> tuple[str, list[str], list[tuple[str, str, str, str]]]:
    lines = subprocess.check_output(
        ["git", "-C", checkout, "show", f"{REV}:{ARRAY}"], text=True
    ).splitlines(keepends=True)
    pinned = "".join(lines[10:15] + ["\n"] + lines[375:380] + ["\n"] + lines[632:641]) + "}\n"
    source = Path(__file__).with_suffix(".cj").read_text()
    source = re.sub(r"^ *@(?:Requires|Ensures|Given|ClosureContracts|Invariant|Decreases)\b.*\n",
                    "", source, flags=re.M)
    members, client = source.split("// SDK client\n")
    members = erase_call(members, "k = i", "predicate(unsafe{getUnchecked(i)})")
    if members[members.index("@ConstSafe"):].rstrip() != pinned.rstrip():
        raise ValueError("erasure changed pinned Array fields, getUnchecked or any")

    # len and getUnchecked are not public. Do not emulate them with size and []
    # or claim to have rebuilt the pinned stdlib. Only the client is compiled.
    client = erase_call(client, "p = p, cells = a.rawptr.contents, answers = a.rawptr.contents",
                        "a.any(pred)")
    client, count = re.subn(r"@Closure\[args\(x\); [^\n]*\]\((\{ x: Bool =>[^{}]*\})\)",
                            r"\1", client)
    if count != 1:
        raise ValueError("expected one counting lambda in observe")
    expected = ["false 0", "true 1", "true 2", "true 3", "false 3", "alias true 2 true true"]
    invoke = "found := invoke(f, x, p, start, n, cells, answers, i)"
    mutations = [
        ("eager-advanced-cursor-evidence", invoke, invoke.replace(", i)", ", cur)"),
         "[call.precondition:assertion.false]"),
        ("eager-duplicate-predicate", invoke, invoke + "\n    " + invoke,
         "[call.precondition:assertion.false]"),
        ("eager-write-through-copy", invoke,
         "var alias: Ref := raw\n    assert acc(alias.contents)\n    " + invoke,
         "[assert.failed:insufficient.permission]"),
        ("eager-counter-overflow", "f.probe.calls < 9223372036854775807",
         "f.probe.calls <= 9223372036854775807", "[assert.failed:assertion.false]"),
    ]
    return client, expected, mutations
