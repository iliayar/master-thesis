"""Run as for reentry.py. Fixed roles, one shared observer, no package parser.

Each open unit sees one body and abstract imports. Link only its checked
edge labels, then cross-check the decisions with full concrete Viper units.
"""
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path
import re
import sys
import tempfile

from reentry import declarations, inspect_source
from replay import change, native, verify
from termination import ranks


MODEL = Path(__file__).with_suffix('.vpr').read_text()
DECLS = declarations(MODEL)
API = MODEL.split('field view:', 1)[0] + '\n'.join(DECLS[n][0] for n in ('session', 'fuel', 'put'))
STORE = MODEL.split('// The client', 1)[0]
CLIENT = '\n{'.join(DECLS['client'])
ROLES = ('inspect', 'poll', 'visit')
YIELD_DROP = '  ensures item.isYield ==> fuel(s) < old(fuel(s))\n'
RETURNS = '  ensures session(s) && fuel(s) <= old(fuel(s))\n'
CALL = re.compile(r'(?m)^( +)(?:\w+ := )?(\w+)\(s(?:,[^\n]*)?\)$')


def signature(role, strict, measure=''):
    header = {'inspect': 'inspect(s: Ref) returns (item: Reply)',
              'poll': 'poll(s: Ref) returns (item: Reply)',
              'visit': 'visit(s: Ref, v: Int)'}[role]
    extra = YIELD_DROP if role == 'poll' and strict else ''
    return f'method {header}\n  requires session(s)\n{RETURNS}{extra}  decreases{measure}'


def body(name):
    return '{' + DECLS[name][1]


def unit(role, implementation, strict, drops):
    # Instrument the actual entry, never the state on return from the call.
    # All cross-role calls in this fixture are standalone statements on s.
    edges = []

    def compare(match):
        space, target = match.groups()
        if target == 'put':  # Independently checked store, no callbacks.
            return match[0]
        if target not in ROLES or target == role:
            raise ValueError(f'unsupported call: {match[0]}')
        down = target in drops
        edges.append((role, target, 'down' if down else 'weak'))
        op = '<' if down else '<='
        return f'{space}assert fuel(s) {op} old(fuel(s))\n{match[0]}'

    checked = CALL.sub(compare, implementation)
    if len(edges) != len(re.findall(r'\b(?:inspect|poll|visit)\(', implementation)):
        raise ValueError('unaccounted dispatch')
    parts = [API]
    for key in ROLES:
        parts.append(signature(key, strict))
        if key == role:
            parts.append(checked)
    return '\n'.join(parts), tuple(edges)


@dataclass(frozen=True)
class Certificate:
    role: str
    implementation: str
    strict: bool  # For poll: proved on yield. For inspect: required from poll.
    edges: tuple


def certify(work, name, role, implementation, strict=False):
    def attempt(label, progress, drops, expected):
        program, edges = unit(role, implementation, progress, drops)
        try:
            verify(work, name + '-' + label, program)
        except RuntimeError as err:
            if 'Silicon found 1 error ' not in str(err) or expected not in str(err):
                raise
            return None
        return Certificate(role, implementation, progress, edges)

    # A failed strengthening is never evidence for the weaker claim.
    # Recheck the entire unit without it. All imported methods are opaque.
    if role == 'poll':
        proof = attempt('yield', True, set(), 'Postcondition of poll might not hold')
        strict = proof is not None
    program, edges = unit(role, implementation, strict, set())
    if role != 'poll' or not strict:
        verify(work, name + '-base', program)
    proof = Certificate(role, implementation, strict, edges)
    drops = set()
    for target in sorted({b for _, b, _ in edges}):
        stronger = attempt('into-' + target, strict, drops | {target}, 'Assert might fail')
        if stronger:
            drops.add(target)
            proof = stronger
    print(name, 'yield-drop:', strict, 'edges:', proof.edges, flush=True)
    return proof


def link(*proofs):
    bound = {p.role: p for p in proofs}
    if len(proofs) != len(ROLES) or set(bound) != set(ROLES):
        raise ValueError('need one checked body per role')
    if bound['inspect'].strict and not bound['poll'].strict:
        raise ValueError('missing yield decrease')
    return ranks([edge for p in proofs for edge in p.edges])


def concrete(proofs, order):
    # Independent cross-check with the actual store and selected bodies.
    levels, phases = order
    parts = [STORE]
    for proof in proofs:
        key = proof.role
        measure = f' {levels[key]}, fuel(s), {phases[key]}'
        parts.append(signature(key, proof.strict, measure))
        parts.append(proof.implementation)
    parts.append(CLIENT)
    return '\n'.join(parts)


def checks(work):
    # A new source may call the view before doing any work, even though
    # every yielding normal return spends fuel. Record that dependency too.
    early = change(body('spend'), '{\n  if', '{\n  var nested: Reply\n  nested := inspect(s)\n  if')
    with ThreadPoolExecutor(max_workers=4) as pool:
        # Prove the library without any provider code. Export both variants.
        store = pool.submit(verify, work, 'store-client',
                            STORE + signature('inspect', False) + '\n' + CLIENT)
        workers = [pool.submit(certify, work, 'library-' + str(strict), 'inspect',
                               body('inspect'), strict) for strict in (False, True)]
        weak, strong = (job.result() for job in workers)
        store.result()
        jobs = [pool.submit(certify, work, name, role, impl) for name, role, impl in (
            ('spend', 'poll', body('spend')), ('peek', 'poll', body('peek')),
            ('again', 'visit', body('again')), ('split', 'visit', body('split')),
            ('finish', 'visit', body('finish')), ('early', 'poll', early))]
        spend, peek, again, split, finish, premature = (job.result() for job in jobs)
        try:
            link(strong, peek, again)
        except ValueError as err:
            if str(err) != 'missing yield decrease':
                raise
            print('stale library requirement rejected')
        else:
            raise ValueError('accepted an unmet library assumption')

        tests = []
        for name, source, hook, accept in [
                ('source-pays', spend, again, True), ('callback-pays', peek, split, True),
                ('both-pay', spend, split, True), ('no-cycle', peek, finish, True),
                ('neither-pays', peek, again, False), ('early-cycle', premature, finish, False)]:
            selected = (strong if source.strict else weak, source, hook)
            order = link(*selected)
            if (order is not None) != accept:
                raise ValueError(f'unexpected composition {name}: {order}')
            print('link', name, order, flush=True)
            # Negative controls try a concrete phase order even though no
            # assignment exists. The positive cases use exactly the inferred one.
            if order is None:
                zero = dict.fromkeys(ROLES, 0)
                order = (zero, {**zero, 'inspect': 1})
            tests.append((name, concrete(selected, order), None if accept else 'Method might not terminate'))
        growing = change(body('finish'), '{\n}', '''{
  if (fuel(s) < 9223372036854775807) {
    put(s,fuel(s) + 1)
  }
}''')
        tests.append(('growing-action', unit('visit', growing, False, set())[0], 'postcondition.violated'))
        tests.append(('bad-capture', change(tests[0][1], 'wrapper.capture := s', 'wrapper.capture := wrapper'),
                      'fold.failed'))
        futures = [pool.submit(verify, work, *test) for test in tests]
        for future in futures:
            future.result()


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        native(root, 'open-cycle', inspect_source(Path(sys.argv[1]), 'open_cycle.cj'),
               ['None 0', 'Some(4) 0', 'Some(5) 0', 'Some(4) 0', 'Some(5) 5'])
        checks(root)
