"""Run: CJC=... JAVA=... Z3=... VIPER_JAR=... python3 replay.py /path/to/cangjie_runtime

Fixture-specific lowering, not a Cangjie compiler. Fail closed on changes outside
its supported source shape. Both variants go through the SAME lowering and spec.
"""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from native import duplicate, pinned, run_native

HERE = Path(__file__).resolve().parent


def tokens(source):
    source = re.sub(r"/\*.*?\*/|//[^\n]*", " ", source, flags=re.S)
    return re.findall(r"\w+|->|<-|\S", source)


def lower(cls, factory):
    # Recognize the complete class and factory, including receiver identities,
    # loop condition, returns, and constructor stores. Only the number of actual
    # predicate call statements is variable. None of their effects are erased.
    fixed = '''class FilterIterator<T> <: Iterator<T> {
        private let predicate: (T) -> Bool private let it: Iterator<T>
        init(it: Iterator<T>, predicate: (T) -> Bool) {
            this.it = it this.predicate = predicate
        }
        public func next(): Option<T> { while (let Some(value) <- it.next()) {'''
    tail = 'if (predicate(value)) {return Some(value)} } return None } }'
    body, head, last = tokens(cls), tokens(fixed), tokens(tail)
    if body[:len(head)] != head or body[-len(last):] != last:
        raise ValueError('unsupported FilterIterator class/loop shape')
    fac = '@Frozen public func filter(predicate: (T)->Bool): Iterator<T> {return FilterIterator<T>(this,predicate)}'
    if tokens(factory) != tokens(fac):
        raise ValueError('unsupported factory')
    middle = body[len(head):-len(last)]
    extra = tokens('predicate(value)')
    calls = []
    while middle:
        if middle[:len(extra)] != extra:
            raise ValueError(f'unsupported filter statement: {middle}')
        calls.append('accepted := invoke(closure,value)')  # discard prior result
        middle = middle[len(extra):]
        if middle[:1] == [';']:
            middle = middle[1:]
    calls.append('accepted := invoke(closure,value)')  # condition consumes this result
    template = (HERE / 'iterator.vpr').read_text()
    marker = '// CALLS: emitted in source order from the pinned callback expressions.'
    if template.count(marker) != 1:
        raise ValueError('missing or ambiguous call insertion point')
    return (HERE / 'support.vpr').read_text() + '\n' + template.replace(marker,'\n        '.join(calls))


def verify(work, model, mutant):
    path = work / ('duplicate.vpr' if mutant else 'original.vpr')
    path.write_text(model)
    args = [os.getenv('JAVA', 'java'), '-Xss32m', '-XX:ActiveProcessorCount=2', '-cp',
            str(Path(os.environ['VIPER_JAR']).resolve(strict=True)), 'viper.silicon.SiliconRunner',
            '--z3Exe', os.environ.get('Z3') or shutil.which('z3') or 'z3', str(path)]
    run = subprocess.run(args, cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True, timeout=120)
    if mutant:
        # Only the exact-call invariant is an acceptable reason for rejection.
        expected = 'invariant count(c) == t + at(s)-k'
        line = next(i for i, s in enumerate(model.splitlines(), 1) if expected in s)
        diagnostic = re.search(
            rf'^\s*\[invariant\.not\.preserved:assertion\.false\] Loop invariant count\(c\).*'
            rf'\(duplicate\.vpr@{line}\.\d+--', run.stdout, re.M)
        ok = run.returncode == 1 and 'Silicon found 1 error ' in run.stdout and diagnostic is not None
    else:
        ok = run.returncode == 0 and 'Silicon finished verification successfully' in run.stdout
    if not ok:
        raise RuntimeError(f'{path.name}: unexpected verification result\n{run.stdout[-5000:]}')
    print(f'{path.name}: ' + ('rejected: callback count != consumed inputs' if mutant else 'verified'),
          flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('checkout', type=Path)
    args = parser.parse_args()
    original, factory = pinned(args.checkout.resolve())
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for cls, mutant in ((original, False), (duplicate(original), True)):
            trace = run_native(work, cls, factory, mutant=mutant)
            print('native:', ' | '.join(trace.splitlines()), flush=True)
            verify(work, lower(cls, factory), mutant)


if __name__ == '__main__':
    main()
