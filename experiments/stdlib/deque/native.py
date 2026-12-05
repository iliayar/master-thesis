"""Compile the annotated, relocated upstream class and observe its public API."""

import os
from pathlib import Path
import subprocess


HERE = Path(__file__).resolve().parent

# getUnchecked/setUnchecked are protected in std.core.Array. Use bounds-checked
# indexing of the same SDK array at the same indices in this external package.
# Only their call names change. In particular zeroValue, allocation, copyTo,
# grow, reserve, and toArray retain their SDK/upstream implementations.
ADAPTER = """
extend<T> Array<T> {
    unsafe func replayGet(index: Int64): T { this[index] }
    unsafe func replaySet(index: Int64, value: T): Unit { this[index] = value }
}

// Package-local formatting helper from std.collection is inaccessible. This
// supplies the ToString extension's dependency; the client observes toArray.
func collectionToString<C, T>(col: C): String where C <: Collection<T>, T <: ToString {
    return col.toArray().toString()
}
"""


def run_native(work: Path, text: str, corrected: bool, macro_dir: Path):
    """Use exactly the supplied copy line; corrected selects the oracle only."""
    work, macro_dir = work.resolve(), macro_dir.resolve()
    name = 'corrected' if corrected else 'pinned'
    src, exe = work / f'{name}.cj', work / name
    # Do not import std.collection.*: ArrayDeque and its iterator must always
    # resolve to the declarations in text. Keep its formal.* import and macros.
    package = 'package std.collection\n'
    if text.count(package) != 1:
        raise ValueError('expected pinned std.collection package declaration')
    text = text.replace(package, 'package dequetrial\n\nimport std.collection.Deque\n'
                        'import std.collection.ConcurrentModificationException\n')
    text = text.replace('.getUnchecked(', '.replayGet(').replace('.setUnchecked(', '.replaySet(')
    src.write_text(text + '\n' + ADAPTER + '\n' + (HERE / 'client.cj').read_text())
    subprocess.run([os.environ.get('CJC', 'cjc'), '--import-path', macro_dir, f'-L{macro_dir}',
                    '--int-overflow', 'throwing', src, '-o', exe], cwd=work, check=True, timeout=60)
    trace = subprocess.check_output([exe], cwd=work, text=True, timeout=10)
    after = '[20, 30, 40]' if corrected else '[0, 0, 20]'
    expected = (
        'contiguous before: size=3 capacity=8 sequence=[20, 30, 40]\n'
        'contiguous no growth: size=3 capacity=8 sequence=[20, 30, 40]\n'
        f'contiguous growth: size=3 capacity=12 sequence={after}\n'
        'wrapped before: size=3 capacity=8 sequence=[80, 90, 100]\n'
        'wrapped growth: size=3 capacity=15 sequence=[80, 90, 100]\n'
        'insertion before: size=7 capacity=8 sequence=[2, 3, 4, 5, 6, 7, 8]\n'
        'insertion growth: size=8 capacity=12 sequence=[2, 3, 4, 5, 6, 7, 8, 9]\n'
    )
    if trace != expected:
        raise AssertionError(f'{name}: expected:\n{expected}observed:\n{trace}')
    print(f'native {name}:\n{trace}', end='', flush=True)
    return trace
