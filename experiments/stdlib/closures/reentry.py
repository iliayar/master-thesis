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
from reentry_contracts import infer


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
    observer, = [h.splitlines()[0] for h, _ in decls.values()
                 if h.startswith('function ') and h.splitlines()[0].endswith(': Int')]
    count = re.sub(r': \w+| ', '', observer.removeprefix('function '))
    result = {}
    for name, (header, _) in decls.items():
        if not header.startswith('method ') or name == 'client' or 'decreases' in header:
            continue
        params = dict(re.findall(r'(\w+): (\w+)', header.split(')', 1)[0]))
        measure = next((p for p, ty in params.items() if ty == 'Int'), count)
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
    client = decls['client'][0]
    return change(source, client, client + '\n  decreases')


def refill(source, *, at_zero=False):
    # Mutate only executable statements, before inferring any contracts.
    slot = 'target.it.left'
    guard = f'{slot} < 9223372036854775807'
    if not at_zero:
        guard = f'0 < {slot} && ' + guard
    return change(source, '  g.other := target', f'''  g.other := target
  if ({guard}) {{
    {slot} := {slot} + 1
  }}''')


def one_step(reset):
    # A repeatable transition, independent of the recursive postconditions.
    prefix, rest = reset.split('method inspect(', 1)
    params = rest.split(')', 1)[0]
    args = ','.join(re.findall(r'(\w+): Ref', params)[:-1])
    entry = rest.split('  requires ', 1)[1].splitlines()[0]
    successor = re.sub(r'\bx\b', 'target', entry)
    count = f'remaining({args})'
    return prefix + f'''method cycle({params}) returns (target: Ref)
  requires {entry} && {count} == 2
  ensures {successor} && {count} == 2
  decreases
{{
  var item: Reply
  item := pull({args},x)
  assert item.isYield && item.value == 1
  target := rotate({args})
  assert item.value > 0
}}
'''


def checks(work):
    raw = (HERE / 'reentry.vpr').read_text()
    three = change(raw, '  g.other := first', '''  var third: Ref
  third := new(it,action)
  third.it := src
  third.action := g
  g.other := third''')
    update = 'input.left := input.left - 1'
    with ThreadPoolExecutor(max_workers=4) as pool:
        def rank(source):
            decls = declarations(source)
            measures = candidates(decls)
            edges = list(pool.map(lambda name: prove_edge(work, decls, measures, name), measures))
            return measures, edges

        source = infer(raw)
        measures, edges = rank(source)
        linked = annotate(source, declarations(source), measures, edges)
        alternate = infer(change(three, update, 'input.left := input.left / 2'))
        other, order = rank(alternate)
        alternate = annotate(alternate, declarations(alternate), other, order)

        stuck = infer(change(raw, update, 'input.left := input.left'))
        _, flat = rank(stuck)
        if ranks(flat) is not None:
            raise ValueError('accepted a cycle with no strict edge')
        print('stuttering cycle rejected: no strict edge')

        reset = infer(refill(raw))
        _, weak = edge_unit(declarations(reset), measures, 'visit', '<=')
        # Try the working order on the changed bodies as a negative control.
        bad_order = annotate(reset, declarations(reset), measures, edges)
        jobs = [
            ('linked-cycle', linked),
            ('three-views-halving', alternate),
            ('wrong-capture', infer(change(raw, 'second.action := g', 'second.action := second')),
             'assert.failed'),
            ('stutter-partial-only', stuck),
            ('refill-partial-only', reset),
            ('refill-at-exit', infer(refill(raw, at_zero=True)),
             'postcondition.violated'),
            ('refill-cycle-step', one_step(reset)),
            ('refill-opaque', weak, 'assert.failed'),
            ('refill-linked', bad_order, 'Method might not terminate'),
            ('forged-limit', change(weak, '<= old(v)', '<= old(v) + 1')),
            ('lost-phase', change(linked, 'decreases 0, v, 1', 'decreases 0, v, 0'),
             'Method might not terminate'),
        ]
        futures = [pool.submit(verify, work, *job) for job in jobs]
        for future in futures:
            future.result()


if __name__ == '__main__':
    if sys.argv[1:] == ['--contracts']:
        print(infer((HERE / 'reentry.vpr').read_text()), end='')
        sys.exit()
    with tempfile.TemporaryDirectory() as tmp:
        trace(Path(sys.argv[1]), Path(tmp))
        checks(Path(tmp))
