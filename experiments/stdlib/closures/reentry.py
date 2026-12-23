"""Run as for termination.py, with the cangjie_runtime checkout as argument.

Fixture-specific extraction for one call per recursive method. Silicon checks
edge comparisons against signatures, then the inferred tuples on linked bodies.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess
import sys
import tempfile

import lazy
from replay import HERE, change, native, verify
from termination import ranks


def trace(checkout, work):
    lines = subprocess.check_output(['git', '-C', checkout, 'show', f'{lazy.REV}:{lazy.SDK}'],
                                    text=True).splitlines(keepends=True)
    sdk = ''.join(lines[:7] + lines[13:17] + lines[21:35] + lines[384:403]
                  + lines[472:473] + lines[518:522]) + '}\n'
    source = re.sub(r'\b(Iterator|Iterable)\b', r'Slice\1', sdk + (HERE / 'reentry.cj').read_text())
    native(work, 'reentry', source, ['None 0 false None', 'Some(0) 0 true None',
                                    'Some(1) 0 false None', 'Some(4) 0 true None',
                                    'Some(3) 0 true None'])


def declarations(source):
    # Flat declarations in this hand lowering. No private fields, predicate
    # definitions or observer equations are exported to an edge proof.
    src = re.sub(r'//.*', '', source)
    parts = re.split(r'(?m)^(?=(?:predicate|function|method) )', src)
    return {part.split('(', 1)[0].split()[1]: part.strip().split('\n{', 1)
            for part in parts[1:]}


def candidates(decls):
    # Prefer the integer argument; otherwise try the shared state's numeric
    # observation. Both must be nonnegative and prove the call comparisons.
    observer, = [name for name, (h, _) in decls.items()
                 if h.startswith('function ') and h.splitlines()[0].endswith(': Int')]
    result = {}
    for name, (header, _) in decls.items():
        if not header.startswith('method ') or 'decreases' in header:
            continue
        params = dict(re.findall(r'(\w+): (\w+)', header.split(')', 1)[0]))
        measure = next((p for p, ty in params.items() if ty == 'Int'), f'{observer}({next(iter(params))})')
        result[name] = (params, measure)
    return result


def edge_unit(decls, measures, caller, op):
    # No callee body is visible, including the body of the other half of
    # the cycle. Check the comparison BEFORE using its postcondition.
    target, = measures.keys() - {caller}
    _, before = measures[caller]
    formals, after = measures[target]
    body = decls[caller][1]
    site, = re.findall(rf'(?m)^ +(?:\w+ := )?{target}\([\w.,]+\)$', body)
    actuals = dict(zip(formals, site.split('(')[1][:-1].split(','), strict=True))
    after = re.sub(r'\b\w+\b', lambda m: actuals.get(m[0], m[0]), after)
    body = change(body, site, f'    assert 0 <= {after} && {after} {op} old({before})\n' + site)
    unit = ['adt Reply { Stop() Yield(value: Int) }']
    for name, (header, _) in decls.items():
        if name == 'client':
            continue
        if name in measures:
            header += '\n  decreases'
        if name == caller:
            header += f'\n{{\n  assert 0 <= {before}' + body
        unit.append(header)
    return target, '\n\n'.join(unit)


def prove_edge(work, decls, measures, caller):
    target, strict = edge_unit(decls, measures, caller, '<')
    try:
        verify(work, caller + '-strict', strict)
    except RuntimeError as err:
        # Only a failed candidate assertion warrants trying a weaker order.
        if 'Silicon found 1 error ' not in str(err) or 'Assert might fail' not in str(err):
            raise
        _, weak = edge_unit(decls, measures, caller, '<=')
        verify(work, caller + '-weak', weak)
        return caller, target, 'weak'
    return caller, target, 'down'


def annotate(source, decls, measures, edges):
    ordering = ranks(edges)
    if ordering is None:
        raise ValueError('cycle has no strict decrease')
    level, phase = ordering
    for name, (_, measure) in measures.items():
        header = decls[name][0]
        clause = f'decreases {level[name]}, {measure}, {phase[name]}'
        source = change(source, header, header + '\n  ' + clause)
        print(name, clause)
    return source


def refill(source, *, at_zero=False):
    # Undo the decrement on re-entry. Keep the final item's normal exit
    # intact unless explicitly testing the separate postcondition failure.
    guard = 'count < 9223372036854775807'
    if not at_zero:
        guard = '0 < count && ' + guard
    test = guard.replace('count', 'g.a.it.left')
    source = change(source, '  g.other := target', f'''  g.other := target
  if ({test}) {{ g.a.it.left := g.a.it.left + 1 }}''')
    test = guard.replace('count', 'old(remaining(g))')
    return change(source, 'remaining(g) == old(remaining(g))\n',
                  f'remaining(g) == ({test} ? old(remaining(g)) + 1 : old(remaining(g)))\n')


def checks(work):
    source = (HERE / 'reentry.vpr').read_text()
    decls = declarations(source)
    measures = candidates(decls)
    with ThreadPoolExecutor(max_workers=4) as pool:
        edges = list(pool.map(lambda name: prove_edge(work, decls, measures, name), measures))
        linked = annotate(source, decls, measures, edges)
        reset = refill(source)
        _, weak = edge_unit(declarations(reset), measures, 'visit', '<=')
        # Prove a repeatable transition, not just failure of one ranking.
        one_step = reset.split('method inspect(', 1)[0] + '''
method cycle(g: Ref, x: Ref) returns (target: Ref)
  requires graph(g) && member(g,x) && remaining(g) == 2
  ensures graph(g) && member(g,target) && remaining(g) == 2
  decreases
{
  var item: Reply
  item := pull(g,x)
  assert item.isYield && item.value == 1
  target := rotate(g)
  assert item.value > 0
}
'''
        jobs = [
            ('linked-cycle', linked),
            ('refill-partial-only', reset.split('method client(', 1)[0]),
            ('refill-at-exit', refill(source, at_zero=True).split('method client(', 1)[0],
             'postcondition.violated'),
            ('refill-cycle-step', one_step),
            ('refill-opaque', weak, 'assert.failed'),
            ('refill-linked', refill(linked), 'Method might not terminate'),
            ('forged-limit', change(weak, '<= old(v)', '<= old(v) + 1')),
            ('lost-phase', change(linked, 'decreases 0, v, 1', 'decreases 0, v, 0'),
             'Method might not terminate'),
        ]
        futures = [pool.submit(verify, work, *job) for job in jobs]
        for future in futures:
            future.result()


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        trace(Path(sys.argv[1]), Path(tmp))
        checks(Path(tmp))
