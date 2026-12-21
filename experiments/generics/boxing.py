"""Run as python3 experiments/generics/boxing.py with the replay.py environment."""
from concurrent.futures import ThreadPoolExecutor

from replay import HERE, change, verify


# Two canonical, non-null Boolean codes. Neither is a Viper heap allocation.
CODES = '''
domain Codes {
  function code(b: Bool): Ref
  axiom distinct {
    code(true) != null && code(false) != null && code(true) != code(false)
  }
}
'''


def replay_boxing():
    model = (HERE / 'boxing.vpr').read_text()
    fresh = '''
method allocation() {
  var saved: Ref := code(true)
  var r: Ref
  r := new()
  assert r != code(true)
}'''
    jobs = [
        ('typed-ref-payloads', model, None),
        ('visible-code', CODES + fresh, None),
        ('unseen-code', CODES + change(fresh, '  var saved: Ref := code(true)\n', ''), 'assert.failed'),
        ('fresh-boxes-not-canonical', '''
field payload: Int
method twice(n: Int) {
  var a: Ref
  var b: Ref
  a := new(payload)
  a.payload := n
  b := new(payload)
  b.payload := n
  assert a == b
}''', 'assert.failed'),
        ('wrong-slot', model + '''
method retype(c: Ref)
  requires c != null
{
  var a: Ref
  a := new(slot)
  a.slot := Entry(Counter(),pack(0,c))
  var prev: Ref
  prev := replace(Cell(),a,c)
}''', 'call.precondition'),
        ('unowned-pointee', model + '''
method steal(v: Ref)
  requires valid(Counter(),v)
{
  cellOf(v).bit := true
}''', 'assignment.failed'),
        ('overflow', change(model, ' && countOf(v) < 2147483647', ''), 'postcondition.violated'),
        ('lost-writeback', change(model, 'prev := replace(Counter(),alias,next)',
                                  'prev := saved'), 'assert.failed'),
        ('no-contradiction-detected', model + '''
method smoke() {
  var r: Ref
  r := new(bit)
  assert false
}''', 'assert.failed'),
    ]
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(verify, jobs))


if __name__ == '__main__':
    replay_boxing()
