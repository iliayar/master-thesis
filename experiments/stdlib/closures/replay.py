"""With cjc 1.2.1, java, z3 on PATH (or CJC/JAVA/Z3) and VIPER_JAR set:
python3 -B experiments/stdlib/closures/replay.py /path/to/cangjie_runtime

Manual translations, not a verifier. Check the source slices, execute native
traces, verify the providers and clients, then require specific proof failures.
"""
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import eager
import lazy
import option
import paths

HERE = Path(__file__).resolve().parent
STDLIB = HERE.parent
EXAMPLES = STDLIB.parent / 'expressiveness'
CJC = os.environ.get('CJC', 'cjc')


def change(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f'not one occurrence of {before!r}')
    return source.replace(before, after)


def native(work, name, source, expected, *, macros=None):
    folder = work / name
    folder.mkdir()
    src = folder / 'trial.cj'
    src.write_text(source)
    exe = folder / 'trial'
    flags = ['--import-path', macros, f'-L{macros}', '--dump-ast', '--dump-to-screen'] if macros else []
    tree = subprocess.check_output([CJC, '--int-overflow', 'throwing', *flags, src, '-o', exe],
                                   cwd=folder, text=True, timeout=60)
    trace = subprocess.check_output([exe], cwd=folder, text=True, timeout=10).splitlines()
    if trace != expected:
        raise ValueError((name, trace, expected))
    print(name, '|', ' | '.join(trace), flush=True)
    return tree


def attachments(work):
    macros = work / 'macros'
    macros.mkdir()
    subprocess.run([CJC, '--compile-macro', '-Woff', 'unused', HERE / 'erase.cj', '-o', macros],
                   cwd=work, check=True, timeout=60)
    src = paths.program()
    # Compile the proposal unchanged. Reintroduce one nested @ at a time
    # to check the compiler restriction independently at each macro site.
    for name, text in [
        ('declaration', change(src, 'return: [args(b); Pure;', 'return: [args(b); @Pure;')),
        ('lambda', change(src, 'args(x); Pure; Ensures[result = x]', 'args(x); @Pure; Ensures[result = x]')),
    ]:
        path = work / (name + '.cj')
        path.write_text(text)
        p = subprocess.run([CJC, '--import-path', macros, f'-L{macros}', path, '-o', work / name],
                           cwd=work, text=True, capture_output=True, timeout=60)
        if not p.returncode or "illegal attribute tokens in macro call, which is '@'" not in p.stderr:
            raise RuntimeError(f'{name}: unexpected compiler result: {p.stderr}')
        print(name, 'rejected: nested @ in macro attributes', flush=True)
    trace = [str(2**63-1), str(2**63-1), '91', '7', '22', 'true']
    tree = native(work, 'paths', src, trace, macros=macros)
    # Same trace after a type-correct change, but xs[0][0] no longer selects
    # the closure. An erasing compiler alone cannot detect this contract loss.
    edited = change(src, 'Array<((Int64) -> Int64, Int64)>', 'Array<(Int64, (Int64) -> Int64)>')
    edited = change(edited, '(incoming, 7)', '(7, incoming)')
    edited = change(edited, '(f, n)', '(n, f)')
    edited = change(edited, '(makeFloor(1), 0)', '(0, makeFloor(1))')
    changed_tree = native(work, 'reordered', edited, trace, macros=macros)
    paths.check(src, tree, changed_tree)


def histories(checkout, work):
    def pinned(path):
        return subprocess.check_output(['git', '-C', checkout, 'show',
                                        f'{option.REV}:stdlib/libs/std/{path}.cj'], text=True).splitlines(True)

    opt = pinned('core/option')
    it = pinned('core/iterator')
    ll = pinned('collection/linked_list')
    # Same extraction as ../replay.py and ../filter/native.py: keep node
    # access checks, exceptions, list version and constructor writes intact.
    src = ''.join([*ll[:7], 'import std.collection.ConcurrentModificationException\n',
                   'extend<T> Option<T> {\n', *opt[67:74], '}\n', *it[36:67], it[472], *it[484:487], '}\n'])
    src = src.replace('func filter(', 'func sourceFilter(')
    src += ''.join([*ll[10:108], 'public class LinkedList<T> {\n', *ll[110:116], *ll[138:152],
                    *ll[193:205], *ll[236:260], *ll[349:364], *ll[685:694]])
    native(work, 'histories', src + (HERE / 'histories.cj').read_text(),
           ['None 0', 'None 1', '1 Some(b) 3', 'initial 0', 'Some(b) 2', 'None 3',
            'filter: detached node, size 0', 'removeIf: version mismatch, size 0'])


def verify(work, name, model, diagnostic=None):
    path = work / (name.replace(' ', '-') + '.vpr')
    path.write_text(model)
    args = [os.getenv('JAVA', 'java'), '-Xss32m', '-XX:ActiveProcessorCount=2', '-cp',
            Path(os.environ['VIPER_JAR']).resolve(strict=True), 'viper.silicon.SiliconRunner',
            '--z3Exe', os.environ.get('Z3') or shutil.which('z3') or 'z3', path]
    proc = subprocess.run(args, cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, timeout=90)
    if diagnostic is None:
        ok = proc.returncode == 0 and 'Silicon finished verification successfully' in proc.stdout
    else:
        ok = proc.returncode == 1 and 'Silicon found 1 error ' in proc.stdout and diagnostic in proc.stdout
    if not ok:
        raise RuntimeError(f'{name} (expected {diagnostic or "success"}):\n{proc.stdout[-2800:]}')
    print(name, 'verified' if diagnostic is None else 'rejected: ' + diagnostic, flush=True)


def replay(checkout, work):
    if not option.REV == eager.REV == lazy.REV:
        raise ValueError('inconsistent stdlib revisions')
    jobs = []
    controls = []

    def enqueue(name, model, mutations=()):
        jobs.append((name, model))
        for label, before, after, diagnostic in mutations:
            controls.append((label, change(model, before, after), diagnostic))

    enqueue('closure-contracts', (EXAMPLES / 'closure-contracts.vpr').read_text())
    enqueue('conditional-callback', (EXAMPLES / 'conditional-callback.vpr').read_text(), [
        ('missing-loan', 'if (x.v < 10) { prepare(a,x) }', '', 'call.precondition'),
        ('reuse-loan', 'prepare(a,x)', 'prepare(a,x); prepare(a,x)', 'call.precondition'),
    ])
    floor = (HERE / 'paths.vpr').read_text()
    enqueue('providers', floor, paths.mutations)
    enqueue('opaque-consumers', paths.opaque(floor))
    cursor = (STDLIB / 'classified-cursor.vpr').read_text()
    progress = cursor + '\n' + (HERE / 'progress.vpr').read_text()
    enqueue('classified-filter', progress, [
        ('lost-finite-progress', 'r.isSome ==> targetExtent(p).bound < targetExtent(q).bound',
         'r.isSome ==> targetExtent(p).bound <= targetExtent(q).bound', 'Loop might not terminate'),
        ('stale-successor', 'fold view(i,p)', 'p := q\n  fold view(i,p)', 'fold.failed'),
    ])
    attachments(work)
    histories(checkout, work)
    for module in (option, eager, lazy):
        name = module.__name__
        source, expected, mutations = module.cases(checkout)
        native(work, name, source, expected)
        enqueue(name, (HERE / (name + '.vpr')).read_text(), mutations)
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(verify, work, *job) for job in jobs + controls]
        failures = [str(f.exception()) for f in futures if f.exception()]
    if failures:
        raise RuntimeError('\n'.join(failures))
    print(f'{len(jobs)} positive units; {len(controls)} single-error controls', flush=True)
    subprocess.run([sys.executable, '-B', STDLIB / 'filter/replay.py', checkout], check=True)


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        replay(Path(sys.argv[1]).resolve(), Path(tmp))
