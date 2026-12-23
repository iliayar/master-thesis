"""Termination certificates for the fixed Ones/Skip/Take slice in termination.vpr.

Each layer sees only its child's abstract predicate, bound and guarded poll.
The concrete composition uses the same bodies without any abstract imports.
"""
import re

from replay import change


# Shared proof interface. Only the translator supplies the caller's entry bound.
OWNER = 'predicate owns(x: Ref)'
BOUND = '''function bound(x: Ref): Int
  requires owns(x)
  ensures result >= 0
  decreases'''
POLL = '''method poll(x: Ref) returns (some: Bool)
  requires owns(x)
  ensures owns(x) && bound(x) <= old(bound(x))
  decreases'''
BELOW = '''method below(x: Ref, entry: Int) returns (some: Bool)
  requires owns(x) && bound(x) < entry
  ensures owns(x) && bound(x) <= old(bound(x))
  decreases'''
EXPORT = '\n\n'.join((OWNER, BOUND, BELOW))
BRIDGE = BELOW + '\n{ some := poll(x) }\n'


def named(unit, provider, child=None):
    """Instantiate proof names, never the shared heap fields."""
    names = {name: provider + '_' + name for name in ('owns', 'bound', 'poll', 'below', 'wrap')}
    if child:
        names.update({'inner_' + name: child + '_' + name for name in ('owns', 'bound', 'below')})
    return re.sub(r'\b(?:inner_)?(?:owns|bound|poll|below|wrap)\b',
                  lambda m: names[m[0]], unit)


def units(model):
    # The input is the closed inference result. Retain the constructor and
    # adapter control flow, including the inferred skip-loop obligations.
    fields, rest = model.split('predicate cursor(', 1)
    fields += 'field ceiling: Int\n\n'
    constructor = rest.split('method wrap(', 1)[1].split('method dispatch(', 1)[0]
    constructor = 'method wrap(' + constructor.replace('cursor(c)', 'inner_owns(c)').replace('cursor(x)', 'owns(x)')
    constructor = change(constructor, 'new(kind,remaining,child)', 'new(kind,remaining,child,ceiling)')
    constructor = change(constructor, '  fold owns(x)', '  x.ceiling := inner_bound(c) + 1\n  fold owns(x)')
    body = rest.split('method adapter(', 1)[1].split('\n{', 1)[1].split('\n}', 1)[0]
    body = body.replace('cursor(x)', 'owns(x)').replace('cursor(c)', 'inner_owns(c)')
    body = body.replace('depth(x)', 'bound(x)').replace('depth(c)', 'inner_bound(c)')
    body = body.replace('dispatch(c)', 'inner_below(c,entry)')
    if 'dispatch(' in body or 'inner_below(c,entry)' not in body:
        raise ValueError('unsupported adapter call')

    # The observer reads a single private proof field, never an abstract
    # observer recursively. Construction and every refold prove the gap.
    layer = OWNER + ''' {
  acc(x.kind) && (x.kind == 1 || x.kind == 2) &&
  acc(x.remaining) && 0 <= x.remaining && x.remaining <= 9223372036854775807 &&
  acc(x.child) && inner_owns(x.child) && acc(x.ceiling) &&
  0 <= x.ceiling && inner_bound(x.child) < x.ceiling
}
''' + BOUND + '''
{ unfolding owns(x) in x.ceiling }
''' + constructor + POLL + '\n{\n  var entry: Int := bound(x)' + body + '\n}\n' + BRIDGE
    leaf = OWNER + ' { acc(x.kind) && x.kind == 0 }\n' + BOUND + '\n{ 0 }\n' + POLL + '\n{ some := true }\n' + BRIDGE
    unknown = named(EXPORT, 'inner')
    opaque = fields + unknown + '\n\n' + layer
    linked = (fields + named(leaf, 'base') + named(layer, 'skip', 'base')
              + named(layer, 'take', 'skip') + '''
method client() decreases {
  var src: Ref
  var skip: Ref
  var take: Ref
  var item: Bool
  src := new(kind)
  src.kind := 0
  fold base_owns(src)
  skip := skip_wrap(src,2,5)
  take := take_wrap(skip,1,1)
  item := take_poll(take)
  item := take_poll(take)
}
''')
    return fields + leaf, opaque, linked


def cases(model):
    leaf, opaque, linked = units(model)
    yield 'opaque-leaf', leaf
    yield 'opaque-adapter', opaque
    yield 'concrete-layers', linked
    yield ('no-construction-gap', change(opaque, 'inner_bound(c) + 1', 'inner_bound(c)'), 'fold.failed')
    yield ('growing-provider', change(opaque, '  }\n  fold owns(x)',
                                     '  }\n  x.ceiling := x.ceiling + 1\n  fold owns(x)'),
           'postcondition.violated')
    # With a bodyless target, a same-receiver call looks nonrecursive to
    # Silicon. Its own entry bound must not admit that call.
    reenter = EXPORT + '\n' + POLL + '\n{ some := below(x,bound(x)) }\n'
    yield 'opaque-reentry', reenter, 'call.precondition:assertion.false'
    yield 'missing-entry-check', change(reenter, ' && bound(x) < entry', '')
    yield 'forged-entry', change(reenter, 'below(x,bound(x))', 'below(x,bound(x)+1)')
    repeat = EXPORT + '''
method twice(c: Ref, entry: Int)
  requires owns(c) && bound(c) < entry
  decreases
{
  var item: Bool
  item := below(c,entry)
  item := below(c,entry)
}
'''
    yield 'opaque-repeat', repeat
    yield ('unbounded-successor', change(repeat, ' && bound(x) <= old(bound(x))', ''),
           'call.precondition:assertion.false')
