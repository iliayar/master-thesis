import tempfile
import unittest
from pathlib import Path

from harness import Toolchain, apply_edits, fingerprints, migrate, ROOT


def site(program, kind, function):
    key, = [k for k, s in program['sites'].items() if kind in s['kinds'] and k.startswith(function + ':')]
    return key


class HarnessTest(unittest.TestCase):
    def tools(self, text):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        return Toolchain(Path(work.name), text.encode())

    def test_function_diff(self):
        caller = '@Ensures[result = x]\nfunc caller(x: Int64): Int64 { f(x) }\n'
        helper = 'func f(x: Int64): Int64 { x }\n'
        gone = 'func gone(x: Int64): Int64 { x }\n'
        old = self.tools(gone + helper + caller).inspect()
        new = self.tools(caller.replace(' = ', '=') + helper.replace('{ x }', '{ x - 1 }')).inspect()
        kept = site(old, 'Assert', 'caller')
        keys = [kept, site(old, 'Ensures', 'f'), site(old, 'Assert', 'f'), site(old, 'Assert', 'gone')]
        state = {'functions': fingerprints(old), 'proofs': {
            k: [{'kind': old['sites'][k]['kinds'][0], 'payload': 'true'}] for k in keys}}
        changes, proofs = migrate(state, fingerprints(new))
        self.assertEqual(changes, {'caller': 'unchanged', 'f': 'changed', 'gone': 'removed'})
        self.assertEqual(list(proofs), [kept])
        changed = self.tools(helper + caller.replace('result = x', 'result > x')).inspect()
        self.assertNotEqual(fingerprints(changed)['caller'], fingerprints(old)['caller'])

    def test_contract_eligibility_follows_visibility(self):
        text = '''private func localOnly(): Int64 { 1 }
internal func packageOnly(): Int64 { localOnly() }
protected func moduleOnly(): Int64 { packageOnly() }
func implicitAccess(): Int64 { moduleOnly() }
public func entry(): Int64 { implicitAccess() }
@Ensures[result = 1]
private func specified(): Int64 { 1 }
'''
        tools = self.tools(text)
        program = tools.inspect()
        exposed = {k.split(':')[0] for k, s in program['sites'].items() if 'Requires' in s['kinds']}
        self.assertEqual(exposed, {'localOnly', 'packageOnly', 'moduleOnly', 'implicitAccess'})
        assertion = site(program, 'Assert', 'entry')
        self.assertIn('Assert might fail', tools.verify({assertion: [{'kind': 'Assert', 'payload': 'false'}]}))
        for name in ('entry', 'specified'):
            forged = {name + ':1': [{'kind': 'Requires', 'payload': 'false'}]}
            self.assertIn('unknown proof site', tools.frontend('--proofs', forged).stderr)

        key = site(program, 'Ensures', 'implicitAccess')
        state = {'functions': fingerprints(program), 'proofs': {key: [{'kind': 'Ensures', 'payload': 'true'}]}}
        explicit = self.tools(text.replace('func implicitAccess', 'internal func implicitAccess')).inspect()
        self.assertEqual(fingerprints(explicit), state['functions'])
        promoted = self.tools(text.replace('func implicitAccess', 'public func implicitAccess')).inspect()
        changes, proofs = migrate(state, fingerprints(promoted))
        self.assertEqual(changes['implicitAccess'], 'changed')
        self.assertEqual(proofs, {})
        self.assertNotIn(key, promoted['sites'])

    def test_protected_sites_and_payloads(self):
        tools = self.tools((ROOT / 'examples/repair.cj').read_text())
        program = tools.inspect()
        key = site(program, 'Invariant', 'countToTen')
        self.assertNotIn('countToTen:1', program['sites'])
        edit = {'site': key, 'annotations': [{'kind': 'Invariant', 'payload': 'i <= 10'}]}
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            apply_edits(program['sites'], {}, [edit, edit])
        for target, kind, text, expected in [
            ('countToTen:1', 'Requires', 'false', 'unknown proof site'),
            (key, 'Ensures', 'true', 'unauthorized proof kind'),
            (key, 'Invariant', 'i <= missing', 'unbound name'),
            (key, 'Invariant', 'true)\n i = 10\n @Assert(true', 'unexpected trailing input'),
        ]:
            with self.subTest(text=text):
                result = tools.frontend('--proofs', {target: [{'kind': kind, 'payload': text}]})
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(expected, result.stderr)
        proofs = apply_edits(program['sites'], {}, [edit])
        self.assertEqual(apply_edits(program['sites'], proofs, [dict(edit, annotations=[])]), {})
        self.assertEqual(tools.verify(proofs), '')

    def test_missing_evidence_and_helper(self):
        text = '''@Given[q: Int]
@Requires[q = x]
@Ensures[result = q]
func f(x: Int64): Int64 { x }
private func h(x: Int64): Int64 { f(x) }
@Ensures[result = x]
public func caller(x: Int64): Int64 { h(x) }
'''
        tools = self.tools(text)
        program = tools.inspect()
        self.assertIn('missing ghost input', tools.frontend('--proofs', {}).stderr)
        proofs = {
            site(program, 'CallProof', 'h'): [{'kind': 'CallProof', 'payload': 'given q = x'}],
            site(program, 'Ensures', 'h'): [{'kind': 'Ensures', 'payload': 'result = x'}],
            site(program, 'Proof', 'caller'): [{'kind': 'Proof', 'payload': 'let y = x; assert y = x'}],
        }
        self.assertEqual(tools.verify(proofs), '')
        proofs[site(program, 'Ensures', 'h')].append({'kind': 'Requires', 'payload': 'false'})
        self.assertIn('precondition of method cj_h might not hold', tools.verify(proofs))
        fixed = self.tools(text.replace('{ f(x) }', '{ @CallProof[given q = x](f(x)) }')).inspect()
        self.assertFalse(any('CallProof' in s['kinds'] for k, s in fixed['sites'].items() if k.startswith('h:')))

    def test_witness_ownership_and_exit_paths(self):
        tools = self.tools('''@Ensures[exists p: Int, q: Int :: p = result && q = x]
func choose(x: Int64): Int64 {
    if (x > 0) {
        @Witness(p = x)
        x
    } else {
        0
    }
}
@Ensures[exists w: Int :: w = result]
func fixed(x: Int64): Int64 {
    @Witness(w = result)
    return x
}
''')
        sites = tools.inspect()['sites']
        exits = {s['line']: k for k, s in sites.items() if 'Witness' in s['kinds']}
        self.assertEqual({line: sites[k]['outputs'] for line, k in exits.items()}, {
            3: {'q': 'Int'}, 5: {'q': 'Int'}, 7: {'p': 'Int', 'q': 'Int'}})
        join, yes, no = exits[3], exits[5], exits[7]
        partial = {join: witness('q = x')}
        self.assertIn('Postcondition of cj_choose', tools.verify(partial))
        proof = {**partial, no: witness('p = result')}
        self.assertEqual(tools.verify(proof), '')
        for bad, reason in [
            ({**proof, yes: witness('p = 0')}, 'duplicate output witness'),
            ({**proof, join: witness('p = 0, q = x')}, 'duplicate output witness'),
            ({**proof, no: witness('p = p')}, 'unbound name'),
            ({**proof, no: witness('p = true')}, 'expected Int'),
            ({**proof, no: witness('p = result; assume false')}, 'unexpected trailing input'),
        ]:
            with self.subTest(bad=bad):
                failure = tools.frontend('--proofs', bad)
                self.assertNotEqual(failure.returncode, 0)
                self.assertIn(reason, failure.stderr)

    def test_witness_is_checked_not_assumed(self):
        tools = self.tools('''@Ensures[exists w: Int64 :: w = result]
func identity(x: Int64): Int64 { return x }
@Ensures[exists w: Int64 :: true]
func bounded(): Int64 { 0 }
@Ensures[exists w: Int :: true]
func defined(x: Int64): Int64 { x }
''')
        program = tools.inspect()
        bad = {site(program, 'Witness', name): witness('w = ' + value) for name, value in [
            ('identity', 'result + 1'), ('bounded', '9223372036854775808'), ('defined', '1 / x')]}
        failure = tools.verify(bad)
        self.assertIn('Postcondition of cj_identity', failure)
        self.assertIn('Postcondition of cj_bounded', failure)
        self.assertIn('Divisor', failure)

    def test_inferred_helper_witness_and_call_binding(self):
        tools = self.tools('''func h(x: Int64): Int64 { x }
@Ensures[exists q: Int :: q = x]
func caller(x: Int64): Int64 { return h(x) }
''')
        program = tools.inspect()
        self.assertEqual(tools.verify({
            site(program, 'Ensures', 'h'): [{'kind': 'Ensures', 'payload': 'exists p: Int :: p = x'}],
            site(program, 'Witness', 'h'): witness('p = result'),
            site(program, 'CallProof', 'caller'): [{'kind': 'CallProof', 'payload': 'bind p as y'}],
            site(program, 'Witness', 'caller'): witness('q = y'),
        }), '')


def witness(payload):
    return [{'kind': 'Witness', 'payload': payload}]
