import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from harness import Toolchain, agent_proofs, apply_edits, migrate, verify_edits, ROOT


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
        previous = {k: [{'kind': old['sites'][k]['kinds'][0], 'payload': 'true'}] for k in keys}
        changes, proofs = migrate(old, new, previous)
        self.assertEqual(changes, {'caller': 'unchanged', 'f': 'changed', 'gone': 'removed'})
        self.assertEqual(list(proofs), [kept])
        changed = self.tools(helper + caller.replace('result = x', 'result > x')).inspect()
        changes, proofs = migrate(old, changed, previous)
        self.assertEqual(changes['caller'], 'changed')
        self.assertNotIn(kept, proofs)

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
        previous = {key: [{'kind': 'Ensures', 'payload': 'true'}]}
        explicit = self.tools(text.replace('func implicitAccess', 'internal func implicitAccess')).inspect()
        self.assertEqual(migrate(program, explicit, previous)[1], previous)
        promoted = self.tools(text.replace('func implicitAccess', 'public func implicitAccess')).inspect()
        changes, proofs = migrate(program, promoted, previous)
        self.assertEqual(changes['implicitAccess'], 'changed')
        self.assertEqual(proofs, {})
        self.assertNotIn(key, promoted['sites'])

    def test_snapshot_replay_and_standalone_view(self):
        source = '''@Pure func valid(x: Int): Bool { x >= 0 }
private func h(x: Int64): Int64 { x }
@Ensures[result = x]
public func entry(x: Int64): Int64 {
    @Assert(x = x)
    h(x)
}
'''
        tools = self.tools(source)
        program = tools.inspect()
        proofs = {
            site(program, 'Ensures', 'h'): [{'kind': 'Ensures', 'payload': 'result = x'}],
            site(program, 'Assert', 'entry'): [
                {'kind': 'Assert', 'payload': 'x = x'},
                {'kind': 'Proof', 'payload': 'assert x = x'},
            ],
        }
        program.pop('sites')
        translated = tools.frontend('--proofs', proofs)
        self.assertEqual(translated.returncode, 0, translated.stderr)
        verified = json.loads(translated.stdout)
        # Neither the saved executable nor its protected postcondition is trusted.
        entry = verified['functions'][1]
        entry['body'][-1]['value'] = {'kind': 'literal', 'type': 'Int64', 'value': 0}
        entry['annotations'].clear()
        state = tools.source.with_suffix('.proof.json')
        state.write_text(json.dumps(dict(original=program, verified=verified)))

        def cli(*args):
            return subprocess.run([sys.executable, ROOT / 'harness.py', *args], capture_output=True, text=True)

        # A malformed saved AST cannot be turned into candidate source.
        valid = state.read_bytes()
        entry['body'][-1]['value']['kind'] = 'integer'
        state.write_text(json.dumps(dict(original=program, verified=verified)))
        rejected = cli(tools.source)
        self.assertEqual(rejected.returncode, 2, rejected.stderr)
        self.assertIn('unknown expression', rejected.stderr)
        state.write_bytes(valid)
        result = cli(tools.source)
        self.assertEqual(result.returncode, 0, result.stderr)
        saved = state.read_bytes()
        restored = json.loads(saved)
        self.assertNotIn(b'"payload":', saved)
        self.assertEqual(restored['original'], program)
        self.assertEqual(agent_proofs(restored['verified']), proofs)
        self.assertEqual(restored['verified'], json.loads(translated.stdout))

        self.assertEqual(tools.verify(proofs), '')
        tools.source.unlink()
        view = cli('--view', state)
        self.assertEqual(view.returncode, 0, view.stderr)
        self.assertIn('@Pure(func valid', view.stdout)
        self.assertIn('@Ensures[result = x]\nprivate func h', view.stdout)
        self.assertIn('@Ensures[result = x]\npublic func entry', view.stdout)
        self.assertEqual(view.stdout.count('@Assert(x = x)'), 2)
        self.assertIn('@Proof(assert x = x)', view.stdout)
        viper = cli('--view-viper', state)
        self.assertEqual(viper.returncode, 0, viper.stderr)
        self.assertIn('method cj_h(', viper.stdout)
        self.assertIn('method cj_entry(', viper.stdout)
        self.assertEqual(viper.stdout, (tools.work / 'checked.vpr').read_text())

        tools.source.write_text(source.replace('{ x }', '{ 0 }').replace('>= 0', '> 0'))
        inspection = json.loads(cli('--inspect', tools.source).stdout)
        self.assertEqual(inspection['changes'], {'h': 'changed', 'entry': 'unchanged', 'valid': 'changed'})
        self.assertEqual(inspection['proofs'], {k: v for k, v in proofs.items() if k.startswith('entry:')})
        failed = cli(tools.source)
        self.assertEqual(failed.returncode, 1, failed.stderr)
        self.assertIn('Postcondition of cj_entry', failed.stderr)
        self.assertEqual(state.read_bytes(), saved)

    def test_model_replay_uses_current_import_paths(self):
        with tempfile.TemporaryDirectory() as work:
            source = Path(work) / 'client.cj'
            source.write_bytes((ROOT / 'examples/reverse.cj').read_bytes())
            state = source.with_suffix('.proof.json')

            def cli(*args):
                return subprocess.run([sys.executable, ROOT / 'harness.py', *args], capture_output=True, text=True)

            result = cli(source)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn('assuming std.core.RawArray<Int64> contracts', result.stdout)
            saved = state.read_bytes()
            # A saved model can be displayed but cannot supply missing dependencies.
            view = cli('--view-viper', state)
            self.assertEqual(view.returncode, 0, view.stderr)
            self.assertIn('Client proof assuming contracts of std.core.RawArray<Int64>', view.stdout)
            missing = cli('--import-path', work, '--import-path', ROOT / 'models', source)
            self.assertNotEqual(missing.returncode, 0)
            self.assertIn('sources for std.core not found', missing.stderr)
            self.assertEqual(state.read_bytes(), saved)

    def test_proof_cannot_rewrite_user_ghost_local(self):
        tools = self.tools('''public func check(x: Int64): Int64 {
    @Ghost var saved = x
    @Assert(saved = x)
    return x
}
''')
        step = site(tools.inspect(), 'Proof', 'check')
        candidate = {step: [{'kind': 'Proof', 'payload': 'saved = 0'}]}
        rejected = tools.frontend('--proofs', candidate)
        self.assertNotEqual(rejected.returncode, 0)
        self.assertIn('assignment requires a mutable proof local', rejected.stderr)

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
        self.assertEqual(agent_proofs(json.loads(tools.checked.read_bytes())), proofs)

    def test_verifier_edit_rejection_and_retry(self):
        tools = self.tools((ROOT / 'examples/repair.cj').read_text())
        program = tools.inspect()
        key = site(program, 'Invariant', 'countToTen')
        sites = program['sites']

        def attempt(kind, payload, timeout=60):
            edits = [dict(site=key, annotations=[dict(kind=kind, payload=payload)])]
            return verify_edits(tools, sites, {}, edits, timeout)

        for timeout in (0, -1, 181, True, 1.5, '60'):
            with self.subTest(timeout=timeout):
                proofs, feedback = attempt('Invariant', 'i <= 10', timeout)
                self.assertEqual(proofs, {})
                self.assertIn('timeout_seconds', feedback['diagnostics'])
        self.assertIn('expected one of', attempt('Requires', 'false')[1]['diagnostics'])
        proofs, rejected = attempt('Invariant', 'i <= missing')
        self.assertEqual(proofs, {})
        self.assertIn('unbound name', rejected['diagnostics'])
        proofs, failed = attempt('Invariant', 'true')
        self.assertEqual(failed['status'], 'failed')
        self.assertIn('Postcondition of cj_countToTen', failed['diagnostics'])
        self.assertEqual(proofs[key][0]['payload'], 'true')
        proofs, passed = attempt('Invariant', 'i <= 10', 180)
        self.assertEqual(passed['status'], 'verified')
        self.assertEqual(agent_proofs(json.loads(tools.checked.read_bytes())), proofs)

    def test_proof_helpers_and_quantifier_triggers(self):
        tools = self.tools('''@Given[xs: Seq<Int>]
@Ensures[result]
public func entry(): Bool { true }
''')
        sites = tools.inspect()
        helper = site(sites, 'Pure', 'entry')
        step = site(sites, 'Assert', 'entry')
        proofs = {
            helper: [{'kind': 'Pure', 'payload': 'Ensures[result = x]\nfunc same(x: Int): Int { x }'}],
            step: [{'kind': 'Assert', 'payload': 'forall i: Int :: {same(i)} {xs[i]} 0 <= i && i < xs.size ==> same(i) = i'}],
        }
        self.assertEqual(tools.verify(proofs), '')
        saved = json.loads(tools.checked.read_bytes())
        self.assertEqual(agent_proofs(saved), proofs)
        for group, error in [
            ('{i}', 'trigger term'),
            ('{same(i + 1)}', 'invalid expression in forall trigger'),
            ('{same(i)} {same(j)}', 'cover all bound variables'),
        ]:
            with self.subTest(group=group):
                proofs[step][0]['payload'] = f'forall i: Int, j: Int :: {group} same(i) = i && same(j) = j'
                with self.assertRaisesRegex(ValueError, error):
                    tools.verify(proofs)
        # A helper still has to establish its contract, even if never called.
        proofs[helper][0]['payload'] = 'Ensures[false] func lie(): Bool { true }'
        self.assertIn('Postcondition of pure_lie', tools.verify({helper: proofs[helper]}))
        for payload in ('func axiom(): Bool', 'func entry(): Bool { true }',
                        'Ensures[missing] func typo(): Bool { true }'):
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    tools.verify({helper: [{'kind': 'Pure', 'payload': payload}]})

    def test_callproof_uses_member_formals_not_caller_outputs(self):
        tools = self.tools('''import std.collection.ArrayList

@Given[before: ArrayList<Bool>.Q]
@Requires[a.state(before) && 0 < ArrayList<Bool>.contents(before).size]
@Ensures[exists after: ArrayList<Bool>.Q :: a.state(after) &&
    ArrayList<Bool>.contents(after) = ArrayList<Bool>.contents(before)[0 := true]]
public func write(a: ArrayList<Bool>): Unit {
    a[0] = true
    let x = a[0]
}
''')
        program = tools.inspect()
        sites = program['sites']
        calls = {s['callee']: key for key, s in sites.items() if 'CallProof' in s['kinds']}
        setter, getter = calls['indexSet'], calls['indexGet']
        self.assertEqual(sites[setter]['inputs'], {'q': 'ArrayList<Bool>.Q'})
        self.assertEqual(sites[setter]['outputs'], {'r': 'ArrayList<Bool>.Q'})
        self.assertEqual(sites[getter]['inputs'], sites[setter]['inputs'])
        self.assertNotIn('outputs', sites[getter])
        wrong = {setter: [{'kind': 'CallProof', 'payload': 'given q = before; bind after as next'}]}
        with self.assertRaisesRegex(ValueError, "unknown bind 'after'; callee outputs: r"):
            tools.verify(wrong)
        before, after = sorted((k for k, s in sites.items() if 'Ghost' in s['kinds']), key=lambda k: sites[k]['line'])
        proofs = {
            before: [{'kind': 'Ghost', 'payload': 'var current = before'}],
            setter: [{'kind': 'CallProof', 'payload': 'given q = current; bind r as next'}],
            after: [{'kind': 'Proof', 'payload': 'current = next'}],
            getter: [{'kind': 'CallProof', 'payload': 'given q = current'}],
            site(program, 'Witness', 'write'): witness('after = current'),
        }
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
        call = program['sites'][site(program, 'CallProof', 'h')]
        self.assertEqual(call['callee'], 'f')
        self.assertEqual(call['inputs'], {'q': 'Int'})
        self.assertIn("missing ghost input 'q' of type Int", tools.frontend('--proofs', {}).stderr)
        proofs = {
            site(program, 'CallProof', 'h'): [{'kind': 'CallProof', 'payload': 'given q = x'}],
            site(program, 'Ensures', 'h'): [{'kind': 'Ensures', 'payload': 'result = x'}],
            site(program, 'Proof', 'caller'): [{'kind': 'Proof', 'payload': 'let y: Int = x; assert y = x'}],
        }
        self.assertEqual(tools.verify(proofs), '')
        self.assertEqual(agent_proofs(json.loads(tools.checked.read_bytes())), proofs)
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
        self.assertEqual(agent_proofs(json.loads(tools.checked.read_bytes())), proof)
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
