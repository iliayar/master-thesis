"""Run with VIPER_JAR set and java/z3 on PATH (or set JAVA and Z3).

Two hand-written Viper units. Only signatures cross the proof boundary.
This fixture assembly is not a general Viper parser or proof importer.
"""
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def change(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f'expected one occurrence of {before!r}')
    return text.replace(before, after)


def client_unit(library):
    # The first block includes the common heap layout and the abstract flip
    # signature. Supply a checked body for flip, not a conformance axiom.
    layout, *methods = library[library.index('adt Slot'):].split('\nmethod ')
    layout += '\nmethod ' + methods.pop(0).split('\n\n', 1)[0]
    headers = []
    for block in methods:
        signature, _ = block.split('\n{', 1)
        headers.append('method ' + signature)
    clients = (HERE / 'clients.vpr').read_text()
    clients = change(clients, '// Import slot layout and flip obligation', layout)
    return change(clients, '// Import proved library contracts', '\n\n'.join(headers))


def verify(job):
    name, model, diagnostic = job
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / f'{name}.vpr'
        path.write_text(model)
        cmd = [os.getenv('JAVA', 'java'), '-Xss32m', '-XX:ActiveProcessorCount=2', '-cp',
               Path(os.environ['VIPER_JAR']).resolve(strict=True), 'viper.silicon.SiliconRunner',
               '--z3Exe', os.environ.get('Z3') or shutil.which('z3') or 'z3', path]
        p = subprocess.run(cmd, cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=30)
    if diagnostic:
        ok = p.returncode == 1 and 'Silicon found 1 error ' in p.stdout and diagnostic in p.stdout
    else:
        ok = p.returncode == 0 and 'Silicon finished verification successfully' in p.stdout
    if not ok:
        raise RuntimeError(f'{name}: expected {diagnostic or "success"}\n{p.stdout[-1800:]}')
    print(name, 'rejected: ' + diagnostic if diagnostic else 'verified', flush=True)


def replay():
    lib = (HERE / 'library.vpr').read_text()
    verify(('library-without-clients', lib, None))
    clients = client_unit(lib)
    jobs = [
        ('opaque-clients', clients, None),
        ('unframed-alias', change(clients,
            '  ensures a.boxValue == old(a.boxValue) && b.boxValue == old(b.boxValue)', ''),
            'assert.failed'),
        ('lost-update', change(lib, 'previous := a.boxValue.payload\n  a.boxValue := Entry(t,x)',
                               'previous := a.boxValue.payload'), 'postcondition.violated'),
        ('half-write', change(lib, 'assert a == b ==> t == u',
                              'a.boxValue := b.boxValue'), 'assignment.failed'),
        ('stale-witness', change(lib, 'p := flip(t,s,first)', 'p := flip(t,s,q)'), 'call.precondition'),
        ('bad-implementation', change(clients, 's.bit := !s.bit', 's.bit := s.bit'), 'postcondition.violated'),
        ('wrong-width', clients + '''
method retype() {
  var a: Ref
  var previous: Val
  a := makeBox(I32(),Num(0))
  previous := replace(I64(),a,Num(2147483648))
}''', 'call.precondition'),
        ('bad-payload', change(clients, 'a := makeBox(Maybe(Truth()),Present(Flag(b)))',
                               'a := makeBox(Maybe(Truth()),Present(Num(1)))'), 'call.precondition'),
        ('no-pointee-rights', clients + '''
method stolenPermission(a: Ref)
  requires acc(a.boxValue) && a.boxValue.payload.isObj && a.boxValue.payload.id != null
{
  var s: Ref := a.boxValue.payload.id
  s.bit := true
}''', 'assignment.failed'),
    ]
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(verify, jobs))


if __name__ == '__main__':
    replay()
