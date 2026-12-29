"""With cjc, java, z3 on PATH and VIPER_JAR set (or set CJC, JAVA, Z3):
python3 experiments/stdlib/deque/replay.py /path/to/cangjie_runtime

Checks the annotated executable tokens against the pinned source. A handwritten
Viper model receives the actual offsets; no general FormalCangjie frontend is used.
All builds, including the candidate correction, use a temporary directory.
"""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from native import run_native

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
REV = '1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef'
SRC = 'stdlib/libs/std/collection/array_deque.cj'
COPY = re.compile(r'_data\.copyTo\(newArr, (0|_head), (0|_head), _tail - _head\)')
LEX = re.compile(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|\w+|\S', re.S)


def tokens(text):
    return [t for t in LEX.findall(text) if not t.startswith(('//', '/*'))]


def lower(text):
    [(src, dst)] = COPY.findall(text)
    offsets = {'_head': 'h', '0': '0'}
    model = (HERE / 'reserve.vpr').read_text()
    marker = '// CONTIGUOUS_COPY'
    if model.count(marker) != 1:
        raise ValueError('ambiguous contiguous copy site')
    return model.replace(marker, f'buf := copy(oldBuf, buf, {offsets[src]}, {offsets[dst]}, t - h)')


def verify(work, model, corrected):
    path = work / ('corrected.vpr' if corrected else 'pinned.vpr')
    path.write_text(model)
    args = [os.getenv('JAVA', 'java'), '-Xss32m', '-XX:ActiveProcessorCount=2', '-cp',
            Path(os.environ['VIPER_JAR']).resolve(strict=True), 'viper.silicon.SiliconRunner',
            '--z3Exe', os.environ.get('Z3') or shutil.which('z3') or 'z3', path]
    proc = subprocess.run(args, cwd=work, capture_output=True, text=True, timeout=120)
    log = proc.stdout + proc.stderr
    if corrected:
        success = proc.returncode == 0 and 'Silicon finished verification successfully' in log
    else:
        lines = model.splitlines()
        index, = [i for i,line in enumerate(lines) if '// PRESERVATION' in line]
        at = index + (1 if lines[index].lstrip().startswith('assert ') else 2)
        success = (proc.returncode == 1 and 'Silicon found 1 error ' in log and
                   re.search(rf'^\s*\[0\] .*\(pinned\.vpr@{at}\.\d+--', log, re.M))
    if not success:
        raise RuntimeError(f'{path.name}: unexpected verification result\n{log[-5000:]}')
    print(f'{path.name}: ' + ('verified' if corrected else 'rejected at sequence preservation'), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('checkout', type=Path)
    checkout = parser.parse_args().checkout.resolve()
    pinned = subprocess.check_output(['git', '-C', checkout, 'show', f'{REV}:{SRC}'], text=True)
    source = ROOT / 'cangjie/deque_trial/array_deque.cj'
    erased = subprocess.check_output(
        ['make', '-s', '-C', ROOT / 'prototype', 'erase-annotations', f'INPUT={source}'], text=True, timeout=60)
    if tokens(erased) != tokens(pinned) or COPY.findall(pinned) != [('0', '_head')]:
        raise ValueError('annotated class or copy site differs from the pinned implementation')
    fixed = COPY.sub('_data.copyTo(newArr, _head, 0, _tail - _head)', erased)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for text, corrected in ((erased, False), (fixed, True)):
            run_native(work, text, corrected)
            verify(work, lower(text), corrected)


if __name__ == '__main__':
    main()
