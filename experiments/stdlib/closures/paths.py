"""Attachment trial for the six top-level functions in the factory example.

Read cjc 1.2.1's typed dump, not the spelling of a source signature. This
small subset has no overloads, aliases or nested declarations. It checks paths
and argument counts, not assertion typing, effect checking or proof ownership.
"""
from html import unescape
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent


def program():
    page = (HERE.parents[2] / 'webapp/proposal-complete.html').read_text()
    section = page.split('id="callback-path-requirements"', 1)[1]
    example = unescape(section.split('<pre><code>', 1)[1].split('</code></pre>', 1)[0])
    return 'import erase.*\n\n' + example + '\n\n' + (HERE / 'paths.cj').read_text()


def parse_type(text):
    # (tag, children); an arrow's final child is its result. cjc prints
    # products as Tuple<...>, not as a parenthesized argument list.
    tokens = re.findall(r'->|[\w-]+|\S', text)
    pos = 0

    def take(expected=None):
        nonlocal pos
        t = tokens[pos]
        if expected is not None and t != expected:
            raise ValueError(text)
        pos += 1
        return t

    def children(end):
        parts = []
        while tokens[pos] != end:
            if parts:
                take(',')
            parts.append(ty())
        take(end)
        return parts

    def ty():
        tag = take()
        if tag == '(':
            args = children(')')
            take('->')
            return 'arrow', args + [ty()]
        if tokens[pos:pos+1] == ['<']:
            take('<')
            return tag, children('>')
        return tag, []

    result = ty()
    if pos != len(tokens):
        raise ValueError(text)
    return result


def roots(tree, name):
    headers = list(re.finditer(rf'^    FuncDecl: {name} .*?^      ty: (.*?)$', tree, re.M | re.S))
    if len(headers) != 1:
        raise ValueError(f'not one resolved {name} declaration')
    header = headers[0]
    tag, types = parse_type(header[1])
    params = tree[header.end():].split('\n        }', 1)[0]
    names = re.findall(r'^          FuncParam: (\w+) ', params, re.M)
    if tag != 'arrow' or len(names) + 1 != len(types):
        raise ValueError((name, names, types))
    return dict(zip(names + ['return'], types))


def attach(signature, entries):
    found = set()
    for path, arity in entries:
        root = re.match(r'\w+', path)[0]
        if root not in signature:
            raise ValueError('unknown root')
        ty = signature[root]
        occurrence = [root]
        rest = path[len(root):]
        while rest:
            tag, parts = ty
            step = re.match(r'\.ret|(?:\.args)?\[([0-9]+)\]', rest)
            if not step or (step[0].startswith('.') != (tag == 'arrow')):
                raise ValueError('invalid selector')
            rest = rest[step.end():]
            if step[0] == '.ret':
                ty = parts[-1]
                occurrence.append('ret')
            else:
                i = int(step[1])
                if i >= len(parts) - (tag == 'arrow'):
                    raise ValueError('index out of range')
                ty = parts[i]
                occurrence.append(i)
        if ty[0] != 'arrow':
            raise ValueError('non-arrow')
        if len(ty[1]) != arity + 1:
            raise ValueError('argument count')
        if tuple(occurrence) in found:
            raise ValueError('duplicate')
        found.add(tuple(occurrence))


def check(source, tree, changed_tree):
    plans = {}
    for block in source.split('@ClosureContracts[')[1:]:
        spec, decl = block.split('func ', 1)
        name = decl.split('(', 1)[0]
        entries = re.findall(r'([\w.\[\]]+):\s*\[args\(([^)]*)\)', spec)
        if len(entries) != spec.count('args(') or not entries:
            raise ValueError(spec)
        plan = [(path, len(args.split(','))) for path, args in entries]
        plans[name] = plan
        attach(roots(tree, name), plan)
    if set(plans) != {'makeFloor', 'useFloor', 'interleave', 'atSeven', 'through', 'replace'}:
        raise ValueError(plans)
    print('cjc typed occurrences:', plans, flush=True)
    cases = [
        ('useFloor', [('bad', 1)], 'unknown root'),
        ('useFloor', [('make[0]', 1)], 'invalid selector'),
        ('through', [('run.args[1]', 1)], 'index out of range'),
        ('replace', [('xs[1][0]', 1)], 'index out of range'),
        ('replace', [('xs[0][1]', 1)], 'non-arrow'),
        ('through', [('run', 1)] * 2, 'duplicate'),
        ('through', [('run.args[0]', 1), ('run.args[00]', 1)], 'duplicate'),
        ('through', [('run.args[0]', 2)], 'argument count'),
        ('replace', plans['replace'], 'non-arrow'),  # recompile after tuple reorder
    ]
    for index, (name, plan, reason) in enumerate(cases):
        signature = roots(changed_tree if index == len(cases)-1 else tree, name)
        try:
            attach(signature, plan)
        except ValueError as exc:
            if str(exc) != reason:
                raise
        else:
            raise AssertionError((name, plan, reason))
    print('attachment rejections:', len(cases), 'including retyped tuple', flush=True)


def opaque(model):
    # Keep exactly the same method contracts; hide all constructors and bodies.
    prefix, rest = model.split('// BEGIN REPRESENTATIONS')
    providers, clients = rest.split('// END REPRESENTATIONS')[1].split('// END PROVIDERS')
    providers = providers[:providers.index('method execute')] + providers[providers.index('method floorCall'):]
    views = re.sub(r'^\{[^}]*\}', '', providers, flags=re.M)
    return prefix + 'domain Factory {}\ndomain Runner {}\ndomain Arrow {}\n' + views + clients


mutations = [
    ('captured-wrong-bound', 'f := Floor(a)', 'f := Floor(0)', 'postcondition.violated'),
    ('last-call-wins', 'floorCall(first,hi,v)', 'floorCall(second,hi,v)', 'call.precondition'),
    ('wrong-pure-value', 'r := f.bound', 'r := x', 'postcondition.violated'),
    ('bad-argument', 'f := Identity()', 'f := Zero()', 'postcondition.violated'),
    ('alias-overwrite', 'Entry(incoming,7)', 'Entry(Zero(),7)', 'fold.failed'),
    ('recursive-provider', 'f := Floor(a)', 'f := make(g,a)', 'decreasing'),
    ('pure-is-not-stable', 'assert before && !after', 'assert before == after', 'assert.failed'),
    ('stale-pure-evidence', 'after := callAbove(box,1,box.threshold)', 'after := callAbove(box,1,0)', 'call.precondition'),
]
