"""Run with the same environment and cangjie_runtime argument as replay.py.
Infer measures for the hand-lowered chain examples. The package-link cases
use hand-supplied summaries. This is not a Cangjie parser or package verifier.
"""
from concurrent.futures import ThreadPoolExecutor
from graphlib import CycleError, TopologicalSorter
from pathlib import Path
import re
import subprocess
import sys
import tempfile

import lazy
import opaque_termination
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


def infer(source):
    """Propose annotations for unary chain predicates and receiver methods.

    Only match the small Viper fragment used below. The matches are guesses,
    never proof evidence: Silicon checks the resulting program including every
    recursive call, the depth function and the extra preservation conditions.
    """
    shape = re.search(
        r'predicate (\w+)\((\w+): Ref\) \{[^{}]*?'
        r'(\2(?:\.\w+)? != (?:0|null)) ==>[^{}]*?&&\s*\1\(\2\.(\w+)\)\)?\s*\}',
        source)
    if not shape:
        raise ValueError('no guarded recursive chain predicate')
    pred, x, guard, field = shape.groups()
    owner = f'{pred}({x})'
    depth = f'''
function depth({x}: Ref): Int
  requires {owner}
  ensures result >= 0
  decreases {owner}
{{ unfolding {owner} in ({guard} ? 1 + depth({x}.{field}) : 0) }}
'''
    prelude, *methods = source.split('\nmethod ')
    bodies = {}
    for method in methods:
        header, body = method.split('\n{', 1)
        name = header.split('(', 1)[0]
        if header.startswith(f'{name}({x}: Ref)') and f'requires {owner}' in header:
            bodies[name] = body

    # A direct receiver call preserves the candidate; a call on an owned
    # projection may lower it. No such inference for arbitrary references.
    edges = []
    for name, body in bodies.items():
        children = set(re.findall(rf'var (\w+): Ref := {x}\.{field}\b', body))
        children.add(f'{x}.{field}')
        for target, arg in re.findall(r'\b(\w+)\(([\w.]+)\)', body):
            if target in bodies:
                relation = 'down' if arg in children else 'weak' if arg == x else 'unknown'
                edges.append((name, target, relation))
    order = ranks(edges)
    if order is None:
        raise ValueError('no ordering for the candidate chain measure')
    level, phase = order

    result = [prelude, depth]
    for method in methods:
        header, body = method.split('\n{', 1)
        name = header.split('(', 1)[0]
        if name in bodies:
            header += f'\n  ensures depth({x}) <= old(depth({x}))'
            header += f'\n  decreases {level.get(name, 0)}, depth({x}), {phase.get(name, 0)}'
        else:
            header += '\n  decreases'
        # In a normalized countdown, an early exit sets the stop flag
        # instead of decrementing. Preserve the child bound across polls.
        def countdown(match):
            stop, counter, child = match.groups()
            return (match[0] + f'\n      invariant depth({child}) < old(depth({x}))'
                    + f'\n      decreases {stop} ? 0 : {counter}')

        body = re.sub(rf'while \(!(\w+) && ([\w.]+) > 0\)\n'
                      rf'(?: +invariant [^\n]+\n)* +invariant {pred}\((\w+)\)',
                      countdown, body)
        result.append(f'\nmethod {header}\n{{{body}')
    return ''.join(result)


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
    source = (HERE / 'termination.vpr').read_text()
    model = infer(source)
    # A second shape and guard, from the existing two-stack queue. A method
    # returning its permission might have changed the tail's depth.
    queue = (STDLIB.parent / 'expressiveness/queue.vpr').read_text()
    chain = queue[queue.index('field front:'):queue.index('predicate queue(')]
    walk = chain + '''
method walk(x: Ref)
  requires owned(x)
  ensures owned(x)
{
  unfold owned(x)
  if (x != null) { walk(x.tail) }
  fold owned(x)
}
'''
    twice = change(walk, 'walk(x.tail)', 'walk(x.tail); walk(x.tail)')
    direct = change(walk, 'ensures owned(x)', 'ensures owned(x) decreases owned(x)')
    growing = change(source, '  }\n  fold cursor(x)', '''  }
  var extra: Ref
  extra := wrap(c,1,1)
  x.child := extra
  fold cursor(x)''')
    constant = change(model, 'decreases 0, depth(x), 1', 'decreases 0')
    constant = change(constant, 'decreases 0, depth(x), 0', 'decreases 1')
    progress = (STDLIB / 'classified-cursor.vpr').read_text() + '\n' + (HERE / 'progress.vpr').read_text()
    jobs = [
        ('missing-dispatch-edge', hidden),
        ('linked-dispatch', change(hidden, 'decreases 1', 'decreases 1 { reenter(x) }'),
         'Method might not terminate'),
        ('take-skip', model),
        ('new-wrapper', reset, 'Method might not terminate'),
        ('predicate-once', direct),
        ('predicate-twice', change(direct, 'walk(x.tail)', 'walk(x.tail); walk(x.tail)'),
         'Method might not terminate'),
        ('inferred-twice', infer(twice)),
        ('growing-child-ownership', growing),
        ('growing-child', infer(growing), 'postcondition.violated'),
        ('constant-rank', constant, 'Method might not terminate'),
        ('stuck-skip', infer(change(source, 'if (item) { x.remaining := x.remaining - 1 }',
                                   'if (item) { }')), 'Loop might not terminate'),
        ('finite-filter-and-infinite-edge', progress),
        ('non-strict-filter', change(progress, 'r.isSome ==> targetExtent(p).bound < targetExtent(q).bound',
                                     'r.isSome ==> targetExtent(p).bound <= targetExtent(q).bound'),
         'Loop might not terminate'),
    ]
    jobs.extend(opaque_termination.cases(model))
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(verify, work, *job) for job in jobs]
        failures = [str(f.exception()) for f in futures if f.exception()]
    if failures:
        raise RuntimeError('\n'.join(failures))


if __name__ == '__main__':
    if sys.argv[1:] in (['--emit'], ['--opaque'], ['--linked']):
        model = infer((HERE / 'termination.vpr').read_text())
        if sys.argv[1] != '--emit':
            _, opaque, linked = opaque_termination.units(model)
            model = opaque if sys.argv[1] == '--opaque' else linked
        print(model, end='')
        sys.exit()
    link_cases()
    with tempfile.TemporaryDirectory() as tmp:
        sdk_trace(Path(sys.argv[1]), Path(tmp))
        proofs(Path(tmp))
