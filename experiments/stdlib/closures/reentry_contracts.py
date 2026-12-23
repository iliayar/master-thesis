"""Candidate inference for reentry.vpr, not a Viper frontend.

One construction block, distinct names for allocation sites, one numeric
slot, two leaf helpers and two mutually recursive methods. All generated
contracts and folds are obligations, including at the original client.
"""
from collections import defaultdict
import re
from textwrap import indent

from replay import change


def points_to(source, sites):
    # Flow-insensitive inclusion constraints for references. Forwarded
    # parameters and the returned target share names in this lowering.
    refs = set(re.findall(r'(\w+): Ref\b', source))
    assignments = []
    for dest, expr in re.findall(r'(?m)^ +([\w.]+) := (.+)$', source):
        if dest.split('.')[-1] not in refs or '(' in expr:
            continue
        for value in expr.split(' ? ')[-1].split(' : '):
            assignments.append((dest, value))
    for name, args in re.findall(r'(?m)^ +(?:\w+ := )?(\w+)\(([\w.,]+)\)$', source):
        if match := re.search(rf'method {name}\(([^)]*)\)', source):
            for formal, actual in zip(match[1].split(', '), args.split(','), strict=True):
                if formal.endswith(': Ref'):
                    assignments.append((formal.split(':')[0], actual))
    targets = defaultdict(set)
    for site in sites:
        targets[site].add(site)
    while True:
        changed = False
        for dest, value in assignments:
            base, *fields = value.split('.')
            values = targets[base]
            for field in fields:
                values = {v for site in values for v in targets[f'{site}.{field}']}
            if not values <= targets[dest]:
                targets[dest].update(values)
                changed = True
        if not changed:
            return targets


def choices(path, targets):
    if not targets[path]:
        raise ValueError(f'no reference targets for {path}')
    return '(' + ' || '.join(f'{path} == {site}' for site in sorted(targets[path])) + ')'


def split_receiver(body, targets):
    # Silicon needs one known receiver to select a field permission.
    # Split at the first access, after any assignment selecting the target.
    for access in re.finditer(r'(?m)^  .*?\b(\w+)\.\w+', body):
        receiver = access[1]
        sites = sorted(targets[receiver])
        if len(sites) < 2:
            continue
        suffix = body[access.start():]
        cases = suffix
        for site in reversed(sites[:-1]):
            cases = (f'  if ({receiver} == {site}) {{\n{indent(suffix, "  ")}\n'
                     f'  }} else {{\n{indent(cases, "  ")}\n  }}')
        return body[:access.start()] + cases
    return body


def leaf_summary(body, field, count):
    # Symbolically execute a single conditional over the one Int slot.
    # Aliased paths ending in that field are candidates for the same slot;
    # Silicon must justify this from the graph when verifying each body.
    old = f'old({count})'
    access = re.compile(rf'\b\w+(?:\.\w+)*\.{field}\b')
    branch = re.search(r'  if \((.+?)\) \{\n(.*?)  \}(?: else \{\n(.*?)  \})?\s*\Z', body, re.S)
    paths = [('', body)]
    if branch:
        test = access.sub(old, branch[1])
        paths = [(f'({test}) ==> ', branch[2]), (f'!({test}) ==> ', branch[3] or '')]
    clauses = []
    for guard, block in paths:
        state = old
        facts = []
        for dest, expr in re.findall(r'(?m)^ +([\w.]+) := (.+)$', block):
            if access.fullmatch(dest):
                state = '(' + access.sub(state, expr) + ')'
            elif re.fullmatch(r'\w+\(.*\)', expr):
                facts.append(f'{dest} == {access.sub(state, expr)}')
        facts.append(f'{count} == {state}')
        clauses.append('  ensures ' + guard + '(' + ' && '.join(facts) + ')')
    return clauses


def infer(source):
    src = re.sub(r'//.*\n', '', source)
    fields = dict(re.findall(r'field (\w+): (\w+)', src))
    sites = dict(re.findall(r'(\w+) := new\(([^)]+)\)', src))
    targets = points_to(src, sites)
    # Keep allocation identities as proof arguments, not fields on the router.
    extra = [s for s in sites if s != 'g']
    formals = ', '.join(f'{s}: Ref' for s in ['g', *extra])
    args = ','.join(['g', *extra])
    graph, count = f'graph({args})', f'remaining({args})'
    ownership, slots = [], []
    for site, layout in sites.items():
        for field in layout.split(','):
            path = site + '.' + field
            ownership.append(f'acc({path})')
            if fields[field] == 'Ref':
                ownership.append(choices(path, targets))
            else:
                slots.append(path)
    slot, = slots
    initial, = re.findall(rf'(?m)^  {re.escape(slot)} := (\w+)$', src)
    domain, = re.findall(r'(?m)^  requires (.+)$', src)
    goal, = re.findall(rf'(?m)^  assert ({re.escape(slot)} == \d+)$', src)
    ownership.append(re.sub(rf'\b{initial}\b', slot, domain))
    prelude, *methods = src.split('method ')
    result = [prelude.strip(), f'predicate graph({formals})\n{{\n  ' +
              ' &&\n  '.join(ownership) + '\n}',
              f'function remaining({formals}): Int\n  requires {graph}\n  ensures ' +
              re.sub(rf'\b{initial}\b', 'result', domain) +
              f'\n  decreases\n{{ unfolding {graph} in {slot} }}']
    for method in methods:
        header, body = method.strip().split('\n{\n', 1)
        body = body.removesuffix('\n}')
        name, params, rest = re.fullmatch(r'(\w+)\(([^)]*)\)(.*)', header, re.S).groups()
        body = re.sub(r'\b(\w+)\(g,?([\w.]*)\)',
                      lambda m: f'{m[1]}({args}' + (',' + m[2] if m[2] else '') + ')', body)
        if name == 'client':
            call, = re.findall(r'(?m)^  \w+ := inspect\(.+\)$', body)
            body = change(body, call, f'  fold {graph}\n{call}\n  unfold {graph}')
            result.append(f'method {header}\n{{\n{body}\n}}')
            continue
        signature = change(header, 'g: Ref', formals)
        requires = [graph]
        for p, ty in re.findall(r'(\w+): (\w+)', params):
            if p != 'g':
                # Try equality between a scalar input and the observed slot.
                requires.append(choices(p, targets) if ty == 'Ref' else f'{p} == {count}')
        clauses = ['  requires ' + ' && '.join(requires), f'  ensures {graph}']
        if name in ('pull', 'rotate'):
            for ref in re.findall(r'(\w+): Ref', rest):
                clauses.append('  ensures ' + choices(ref, targets))
            clauses.extend(leaf_summary(body, slot.split('.')[1], count))
            clauses.append('  decreases')
            body = f'  unfold {graph}\n{split_receiver(body, targets)}\n  fold {graph}'
        else:
            # Propagate the client's normal-return goal around the cycle.
            clauses.append('  ensures ' + goal.replace(slot, count))
        result.append('\n'.join([f'method {signature}', *clauses, '{', body, '}']))
    return '\n\n'.join(result) + '\n'
