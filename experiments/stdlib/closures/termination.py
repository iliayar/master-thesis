"""Run with the same environment and cangjie_runtime argument as replay.py.
Hand-supplied call summaries, not a Cangjie parser or package verifier.
"""
from concurrent.futures import ThreadPoolExecutor
from graphlib import CycleError, TopologicalSorter
from pathlib import Path
import re
import subprocess
import sys
import tempfile

import lazy
from replay import HERE, STDLIB, change, native, verify


def ranks(edges):
    """Infer (outer level, natural height, phase) for one shared height.

    Edges without a height bound must drop a level. Other edges may stay at
    the same level. At that level, only height-preserving edges need phases.
    """
    if not edges:
        return {}, {}
    if any(r not in ('unknown', 'weak', 'down') for _, _, r in edges):
        raise ValueError('unsupported height relation')
    level = {node: 0 for a, b, _ in edges for node in (a, b)}
    for _ in level:
        changed = False
        for a, b, relation in edges:
            lower = level[b] + (relation == 'unknown')
            if level[a] < lower:
                level[a] = lower
                changed = True
        if not changed:
            break
    else:
        # A longest simple path uses at most |V|-1 edges. Still growing
        # means a cycle contains an edge that may increase the height.
        return None
    successors = {node: set() for node in level}
    for a, b, relation in edges:
        if level[a] == level[b] and relation == 'weak':
            successors[a].add(b)
    phase = {}
    try:
        for a in TopologicalSorter(successors).static_order():
            phase[a] = max((phase[b] + 1 for b in successors[a]), default=0)
    except CycleError:
        return None  # a whole cycle could preserve height
    return level, phase


def link_cases():
    library = [('run', 'step', 'unknown')]
    linked = library + [('step', 'reenter', 'weak'), ('reenter', 'run', 'unknown')]
    wrappers = [('dispatch', 'adapter', 'weak'), ('adapter', 'dispatch', 'down')]
    # On a leaf, invoke a callback that wraps that same leaf in a new Take(1).
    # The next forward goes back to the leaf and the process repeats.
    reset = [('leaf', 'callback', 'weak'), ('callback', 'take', 'unknown'),
             ('take', 'leaf', 'down')]
    for name, edges, expected in [
        ('library with returning target', library + [('step', 'leaf', 'weak')], True),
        ('linked reentry', linked, False),
        ('forwarding without height', [('dispatch', 'adapter', 'weak'),
                                       ('adapter', 'dispatch', 'unknown')], False),
        ('same-height reentry', [('dispatch', 'adapter', 'weak'),
                                 ('adapter', 'dispatch', 'weak')], False),
        ('forwarding with height', wrappers, True),
        ('fresh wrapper via callback', reset, False),
        ('fresh wrapper outside cycle', wrappers + [('client', 'dispatch', 'unknown')], True),
    ]:
        result = ranks(edges)
        if (result is not None) != expected:
            raise ValueError((name, result))
        print(name, result if result else 'no ranking')


def sdk_trace(checkout, work):
    lines = subprocess.check_output(['git', '-C', checkout, 'show', f'{lazy.REV}:{lazy.SDK}'],
                                    text=True).splitlines(keepends=True)
    source = ''.join(lines[:7] + lines[13:17] + lines[21:67] + lines[140:219]
                     + lines[472:473] + lines[483:487] + lines[503:512]) + '}\n'
    # Avoid collisions with implicitly imported std.core types.
    source = re.sub(r'\b(Iterator|Iterable)\b', r'Slice\1', source + (HERE / 'termination.cj').read_text())
    native(work, 'termination', source, ['Some(1) Some(1) None', 'None', 'None', 'Some(1)'])


def proofs(work):
    hidden = '''method run(x: Ref) decreases 2 { step(x) }
method step(x: Ref) decreases 1
method reenter(x: Ref) decreases 0 { run(x) }
'''
    # Project the callback example onto stack height alone. At a leaf the
    # callback constructs a fresh wrapper, undoing the next strict descent.
    reset = '''method poll(h: Int) requires 0 <= h decreases 2*h + 1 {
  if (h > 0) { poll(h-1) } else { callback(h) }
}
method callback(h: Int) requires h == 0 decreases 2*h { poll(h+1) }
'''
    model = (HERE / 'termination.vpr').read_text()
    progress = (STDLIB / 'classified-cursor.vpr').read_text() + '\n' + (HERE / 'progress.vpr').read_text()
    jobs = [
        ('missing-dispatch-edge', hidden),
        ('linked-dispatch', change(hidden, 'decreases 1', 'decreases 1 { reenter(x) }'),
         'Method might not terminate'),
        ('take-skip', model),
        ('new-wrapper', reset, 'Method might not terminate'),
        ('constant-rank', change(change(model, '2*h + 1', '0'), 'decreases 2*h', 'decreases 1'),
         'Method might not terminate'),
        ('stuck-skip', change(model, 'if (item) { x.remaining := x.remaining - 1 }', 'if (item) { }'),
         'Loop might not terminate'),
        ('false-height', change(model, 'fold cursor(x,k+1)', 'fold cursor(x,k)'), 'fold.failed'),
        ('finite-filter-and-infinite-edge', progress),
        ('non-strict-filter', change(progress, 'r.isSome ==> targetExtent(p).bound < targetExtent(q).bound',
                                     'r.isSome ==> targetExtent(p).bound <= targetExtent(q).bound'),
         'Loop might not terminate'),
    ]
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(verify, work, *job) for job in jobs]
        failures = [str(f.exception()) for f in futures if f.exception()]
    if failures:
        raise RuntimeError('\n'.join(failures))


if __name__ == '__main__':
    link_cases()
    with tempfile.TemporaryDirectory() as tmp:
        sdk_trace(Path(sys.argv[1]), Path(tmp))
        proofs(Path(tmp))
