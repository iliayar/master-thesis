"""One fixed inspect slice; annotation erasure and occurrence checks, not a parser."""

from pathlib import Path
import re
import subprocess


REV = "1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef"
SDK = "stdlib/libs/std/core/iterator.cj"


def erase(source: str) -> str:
    # Check evidence at the exact invocation, including the constructor inside
    # return and the poll inside match. A global count of next() is insufficient.
    calls = re.compile(r"@CallProof\[([^\]]+)\]\(([^()\n]+\([^()\n]*\))\)")
    expected = [
        ("given a = a, b = b, q = q, watch = None; bind p as afterSource", "it.next()"),
        ("given n = q", "action(value)"),
        ("given a = a, b = b, q = q, t = t", "InspectIterator<T>(this, action)"),
        ("given a = a, b = b, q = 0, t = t", "source.inspect(record)"),
    ]
    for k, receiver in enumerate(("view", "alias", "view", "alias"), 1):
        q = "0" if k == 1 else f"p{k-1}"
        expected.append((f"given a = a, b = b, q = {q}, watch = Some(t); bind p as p{k}",
                         f"{receiver}.next()"))
    if calls.findall(source) != expected:
        raise ValueError("unexpected inspect evidence, invocation or witness chain")
    source = calls.sub(r"\2", source)
    closure = re.compile(r"@Closure\[(.+)\]\((\{ x: Int64 => t.calls\+\+; t.last = Some\(x\) \})\)")
    targets = closure.findall(source)
    paths = re.findall(r"@ClosureContracts\[action: \[(.+)\]\]", source)
    cursor = re.compile(r"^    @Predicate func cursor\b[^\n]*\{\n.*?^    \}$", re.M | re.S)
    stored = re.findall(r"case Some\(t\) => conforms\(this\.action, \[(.*?)\]\)",
                        "".join(cursor.findall(source)), re.S)
    if (len(targets) != 1 or paths != [targets[0][0]] * 2 or
            [" ".join(spec.split()) for spec in stored] != [targets[0][0]]):
        raise ValueError("expected matching lambda, inspect, constructor and stored action contracts")
    source = cursor.sub("", source)
    source = closure.sub(r"\2", source)
    source = re.sub(r"^\s*@(Given|Predicate|Pure|Requires|Ensures|Decreases|Proof|Assert|ClosureContracts)\b.*$",
                    "", source, flags=re.M)
    if re.search(r"@(?!Frozen\b)", source):
        raise ValueError("unhandled inspect annotation")
    return source


def executable(source: str) -> list[str]:
    source = re.sub(r"/\*.*?\*/|//[^\n]*", "", source, flags=re.S)
    return [line for line in source.splitlines() if line.strip()]


def cases(checkout: Path) -> tuple[str, list[str], list[tuple[str, str, str, str]]]:
    lines = subprocess.check_output(
        ["git", "-C", checkout, "show", f"{REV}:{SDK}"], text=True
    ).splitlines(keepends=True)
    # Iterable, Iterator (including its constructor and iterator), InspectIterator,
    # extension header and inspect. Close the otherwise omitted extension tail.
    pinned = "".join(lines[:7] + lines[13:17] + lines[21:35] + lines[384:403]
                     + lines[472:473] + lines[518:522]) + "}\n"
    annotated = Path(__file__).with_suffix(".cj").read_text()
    sdk, harness = erase(annotated).split("// Harness\n")
    if executable(sdk) != executable(pinned):
        raise ValueError("erased lazy.cj does not match the pinned Iterator.inspect slice")
    # Keep both inherited bodies in the compiled slice. Avoid collisions with
    # the automatically imported SDK's Iterator and Iterable, including inspect.
    native = re.sub(r"\b(Iterator|Iterable)\b", r"Slice\1", pinned + "\n" + harness)
    trace = ["initial 0 None", "Some(4) 1 Some(4)", "Some(9) 2 Some(9)",
             "None 2 Some(9)", "None 2 Some(9)"]
    mutations = [
        ("inspect-lost-capture-evidence", "acc(i.action) && fits(i.action,t) && acc(i.it)",
         "acc(i.action) && acc(i.it)", "call.precondition:assertion.false"),
        ("inspect-missing-call-permission", "invoke(i.action,value,t,q)",
         "exhale acc(t.calls)\n    invoke(i.action,value,t,q)", "call.precondition:insufficient.permission"),
        ("inspect-successor-too-early", "invoke(i.action,value,t,q)",
         "invoke(i.action,value,t,p)", "call.precondition:assertion.false"),
        ("inspect-stale-alias-witness", "two,p2 := baseNext(alias,a,b,p1,Some(t))",
         "two,p2 := baseNext(alias,a,b,0,Some(t))", "call.precondition:insufficient.permission"),
        ("inspect-repeated-action", "invoke(i.action,value,t,q)",
         "invoke(i.action,value,t,q)\n    invoke(i.action,value,t,p)", "fold.failed:assertion.false"),
    ]
    return native, trace, mutations
