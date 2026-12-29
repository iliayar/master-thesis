set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
java=(java -XX:ActiveProcessorCount=2 -cp "$PWD/build/classes:$VIPER_JAR")
z3=$(command -v z3)
stdlib=$1
modules=$2
imports=(--import-path models --import-path "$stdlib" --import-path "$modules")

silicon() {
    "${java[@]}" -Xss16m viper.silicon.SiliconRunner --z3Exe "$z3" "$1.vpr" > "$1.log" 2>&1
}

roundtrip() {
    local input=$1 example base
    example=$(basename "$input" .cj)
    base=$work/$example
    if [[ -f ${input%.cj}.proof.json ]]; then
        python3 harness.py --replay "${imports[@]}" "$input" > "$base.fcj.json"
    else
        build/cj2fcj "${imports[@]}" "$input" > "$base.fcj.json"
    fi
    jq -e 'all(.. | objects; has("payload") | not)' "$base.fcj.json" > /dev/null
    "${java[@]}" fcj.Main "$base.fcj.json" "$base.cj" "$base.vpr"
    build/cj2fcj "${imports[@]}" "$base.cj" > "$base.roundtrip"
    if [[ -f ${input%.cj}.proof.json ]]; then
        # Reparsed standalone source owns every annotation; only ownership is lost.
        jq 'walk(if type == "object" then del(.agentSite) else . end)' "$base.fcj.json" > "$base.standalone"
        cmp "$base.standalone" "$base.roundtrip"
    else
        cmp "$base.fcj.json" "$base.roundtrip"
    fi
    if silicon "$base"; then
        [[ $example != overflow && $example != *-fail ]] &&
            grep -F 'Silicon finished verification successfully' "$base.log" || { cat "$base.log"; exit 1; }
    elif [[ $example == overflow ]]; then
        grep -F 'Silicon found 1 error' "$base.log" &&
            grep -E '\[0\] Assert might fail\. Assertion .* \+ 1 <= 9223372036854775807' "$base.log" ||
            { cat "$base.log"; exit 1; }
    elif [[ $example == *-fail ]]; then
        # Require a verification error in each negative definition. A parser
        # failure or one unrelated error must not make the suite pass.
        grep -E '^Silicon found [0-9]+ errors' "$base.log" || { tail -60 "$base.log"; exit 1; }
        awk '/^(method cj_|function pure_)/ { name=$2; sub(/\(.*/, "", name); sub(/^(cj|pure)_/, "", name) }
             { print name }' "$base.vpr" > "$work/definitions"
        sed -nE 's/^  \[ *[0-9]+\].*\.vpr@([0-9]+)\..*/\1/p' "$base.log" |
            awk 'NR==FNR { names[NR]=$1; next } { print names[$1] }' "$work/definitions" - |
            sort -u > "$work/failed"
        sed -nE 's/^(@Pure )?func (bad[A-Za-z]+)(<[^>]+>)?\(.*/\2/p' "$input" | sort > "$work/expected"
        diff -u "$work/expected" "$work/failed" || { tail -65 "$base.log"; exit 1; }
    else
        cat "$base.log"
        exit 1
    fi
}

for input in examples/arithmetic.cj examples/overflow.cj examples/macros.cj examples/pure.cj \
             tests/spec-pass.cj tests/spec-fail.cj tests/pure-fail.cj tests/order-fail.cj tests/ordering.cj \
             examples/bubble-sort.cj examples/generic-bubble-sort.cj tests/collection-fail.cj \
             examples/reverse.cj tests/returns.cj tests/intrinsic-fail.cj; do
    roundtrip "$input"
done

bad_package() {
    local diagnostic=$1
    shift
    if build/cj2fcj "$@" "$package_client" > "$work/wrong.json" 2> "$work/error"; then
        echo "accepted invalid package: expected $diagnostic" >&2
        exit 1
    fi
    test ! -s "$work/wrong.json"
    grep -F "$diagnostic" "$work/error"
}

package_client=$work/uncontracted.cj
sed 's/if (left > right)/if (left != right)/' "$work/generic-bubble-sort.cj" > "$package_client"
bad_package 'overloaded binary operator' "${imports[@]}"
sed 's/] = key/] != key/' examples/generic-bubble-sort.cj > "$package_client"
bad_package 'no pure contract for bound operator !=' "${imports[@]}"
sed 's/where T <: Comparable<T>/where T <: Greater<T>/g' examples/generic-bubble-sort.cj > "$package_client"
bad_package 'no pure contract for bound operator <=' "${imports[@]}"
sed 's/Ordering.LT/Ordering.Unknown/g' tests/ordering.cj > "$package_client"
bad_package 'unknown Ordering case' "${imports[@]}"

package_client=examples/reverse.cj
bad_package 'model for std.core not found' --import-path "$stdlib"
bad_package 'sources for std.core not found' --import-path models
model=models/std/std.core.model.cj
mkdir "$work/std"
# A malformed first match must not silently fall through to a later root.
sed 's/package std.core/package other.core/' "$model" > "$work/std/std.core.model.cj"
bad_package 'expected package std.core, got other.core' --import-path "$work" "${imports[@]}"
sed 's/index: Int64/index: Bool/' "$model" > "$work/std/std.core.model.cj"
bad_package 'no matching @Intrinsic signature' --import-path "$work" "${imports[@]}"
# The SDK also supports a flat root when there is no module-qualified artifact.
cp "$model" "$work/std.core.model.cj"
rm "$work/std/std.core.model.cj"
build/cj2fcj --import-path "$work" --import-path "$stdlib" examples/reverse.cj > "$work/flat.json"
cmp "$work/reverse.fcj.json" "$work/flat.json"

# Use actual local declarations, not the snapshot or a guessed [] overload.
package_client=examples/bubble-sort.cj
bad_package 'annotated source for std.collection.ArrayList not found' --import-path models
bad_package 'compiled module for std.collection not found' --import-path models --import-path "$stdlib"
bad_package 'model for std.core not found' --import-path "$stdlib" --import-path "$modules"
mkdir "$work/std/collection"
interface=$work/std/collection/list_interface.cj
cp "$stdlib/std/collection/list_interface.cj" "$interface"
list=$stdlib/std/collection/array_list.cj
copy=$work/std/collection/array_list.cj
sed 's/operator func \[\](index: Int64): T/operator func [](index: Int64): Int64/' "$list" > "$copy"
bad_package 'no matching member signature' --import-path "$work" "${imports[@]}"
# Commenting a contract out must remove it, not leave a second input syntax.
package_client=$work/get.cj
printf 'import std.collection.ArrayList\nfunc getFirst(a: ArrayList<Bool>): Bool { a[0] }\n' > "$package_client"
awk 'index($0, "@Given") && !removed { skip=1 }
     skip && index($0, "@") && !index($0, "@Frozen") { sub(/@/, "//@") }
     skip && index($0, "@Frozen") { skip=0; removed=1 }
     { print }' "$list" > "$copy"
bad_package 'no source contract for the resolved member' --import-path "$work" "${imports[@]}"

# Both predicate bodies must resolve against the real declarations.
sed 's/@Predicate/\/\/@Predicate/' "$list" > "$copy"
bad_package 'expected exactly one @Predicate' --import-path "$work" "${imports[@]}"
sed 's/@Ghost type Q = Seq<T>/@Ghost type Q = Seq<Bool>/' "$list" > "$copy"
bad_package 'expected associated type representation' --import-path "$work" "${imports[@]}"
sed 's/func contents(/func other(/' "$list" > "$copy"
bad_package 'associated declarations do not match' --import-path "$work" "${imports[@]}"
rm "$copy" "$interface"
rmdir "$work/std/collection"
mkdir "$work/std/core"
sed 's/this.start + this.len <=/this.start + this.missing <=/' "$stdlib/std/core/array.cj" > "$work/std/core/array.cj"
bad_package 'invalid @Predicate field' --import-path "$work" "${imports[@]}"
package_client=examples/generic-bubble-sort.cj
cp "$stdlib/std/core/array.cj" "$work/std/core/array.cj"
sed 's/this.order(other)/this.order(missing)/' "$stdlib/std/core/comparable.cj" > "$work/std/core/comparable.cj"
bad_package "unbound name 'missing'" --import-path "$work" "${imports[@]}"
# Omitting EQ from <= must break the client proof, even with the same operator name.
sed 's/Ordering.LT || this.order(other) = Ordering.EQ/Ordering.LT/' "$stdlib/std/core/comparable.cj" > "$work/std/core/comparable.cj"
build/cj2fcj --import-path "$work" "${imports[@]}" tests/ordering.cj > "$work/strict.json"
"${java[@]}" fcj.Main "$work/strict.json" "$work/strict.cj" "$work/strict.vpr"
if silicon "$work/strict"; then echo "accepted <= without ties" >&2; exit 1; fi
grep -F 'Assert might fail' "$work/strict.log" || { tail -12 "$work/strict.log"; exit 1; }

# Select another real interface and operator, with a precondition and a
# nontrivial result definition. Neither operand order nor polarity is implicit.
cat > "$work/std/core/comparable.cj" <<'CJ'
package std.core
public interface Less<T> {
    @Pure func allowed(other: T): Bool
    @Pure func ranks(other: T): Bool
    @Requires[this.allowed(other)]
    @Ensures[result = !other.ranks(this)]
    operator func <(other: T): Bool
}
CJ
cat > "$work/bound.cj" <<'CJ'
import std.collection.ArrayList
@Requires[x.allowed(y)]
@Ensures[result = !y.ranks(x)]
@Ensures[result = (x < y)]
public func ordered<E>(a: ArrayList<E>, x: E, y: E): Bool where E <: Less<E> { x < y }
CJ
bound_client() {
    build/cj2fcj --import-path "$work" "${imports[@]}" "$1" > "$work/bound.json"
    "${java[@]}" fcj.Main "$work/bound.json" "$work/bound.out.cj" "$work/bound.vpr"
}
bound_client "$work/bound.cj"
silicon "$work/bound" || { tail -12 "$work/bound.log"; exit 1; }
build/cj2fcj --import-path "$work" "${imports[@]}" "$work/bound.out.cj" > "$work/bound.roundtrip"
cmp "$work/bound.json" "$work/bound.roundtrip"
# Test the two call paths independently: neither may assume its precondition.
for path in executable assertion; do
    if [[ $path == executable ]]; then
        sed '/^@/d' "$work/bound.cj" > "$work/unguarded.cj"
    else
        sed '/^@Requires/d; /ranks/d; s/{ x < y }/{ true }/' "$work/bound.cj" > "$work/unguarded.cj"
    fi
    bound_client "$work/unguarded.cj"
    if silicon "$work/bound"; then echo "unchecked $path operator precondition" >&2; exit 1; fi
    grep -i 'precondition.*might not hold' "$work/bound.log" || { tail -12 "$work/bound.log"; exit 1; }
done
rm "$work/std/core/array.cj" "$work/std/core/comparable.cj"
rmdir "$work/std/core"
package_client=examples/bubble-sort.cj
sed 's/contents: Seq<T>/contents: Seq<Bool>/' "$model" > "$work/std/std.core.model.cj"
bad_package 'expected RawArray.contents' --import-path "$work" --import-path "$stdlib" --import-path "$modules"

package_client=$work/view.cj
for contract in 'acc(a.contents)' '!a.state(q)' 'a.state(1)' 'a.valid()' 'a.missing(q)' \
                'a.state([])' 'q.size = 0' 'q = [1]' 'ArrayList<Int64>.contents([1]).size = 1' \
                'ArrayList<Bool>.contents(q).size = 0' 'ArrayList<Int64>.other(q).size = 0'; do
    printf 'import std.collection.ArrayList\n@Given[q: ArrayList<Int64>.Q]\n@Requires[%s]\nfunc f(a: ArrayList<Int64>): Unit {}\n' \
        "$contract" > "$package_client"
    bad_package '@Requires:' "${imports[@]}"
done

for state in Q 'ArrayList<Bool>.Q' 'ArrayList<Int64>.Missing'; do
    printf 'import std.collection.ArrayList\n@Given[q: %s]\nfunc f(a: ArrayList<Int64>): Unit {}\n' \
        "$state" > "$package_client"
    bad_package 'unknown specification type' "${imports[@]}"
done
member_client() {
    printf 'import std.collection.ArrayList\n@Given[q: ArrayList<Int64>.Q]\nfunc f(a: ArrayList<Int64>): Unit {\n%s\n}\n' \
        "$1" > "$package_client"
    bad_package "$2" "${imports[@]}"
}
member_client 'a[0] = 1' 'missing ghost input'
member_client '@CallProof[given q = [1]](a[0] = 1)' '@CallProof:'
member_client '@CallProof[given q = q; bind typo as next](a[0] = 1)' "unknown bind 'typo'"
member_client $'if (true) { @CallProof[given q = q; bind r as next](a[0] = 1) }\n@Assert(next = q)' "unbound name 'next'"

run_native() {
    # The Nix SDK's interpreter and the shell's RUNPATH may use different glibc versions.
    if [[ -n ${NIX_CC:-} ]]; then
        local loader
        loader=$(patchelf --print-interpreter "$1")
        LD_LIBRARY_PATH="${loader%/*}:$LD_LIBRARY_PATH" "$1"
    else
        "$1"
    fi
}

# Use the same typed erasure for ordinary clients and package-private tests.
for example in bubble-sort generic-bubble-sort ordering reverse returns; do
    "${java[@]}" fcj.Main --erase < "$work/$example.fcj.json" > "$work/$example.erased.cj"
done
core=()
for file in "$stdlib"/std/core/*.cj; do
    core+=("$PWD/build/native/std/core/${file##*/}")
done
client=$PWD/tests/array-clients.cj
sort_client=$PWD/tests/sort-client.cj
generic_client=$PWD/tests/generic-sort-client.cj
(
    cd "$work"
    "$CANGJIE_HOME/bin/cjc" --import-path "$modules" -L"$modules/std" bubble-sort.erased.cj "$sort_client" -o sort
    run_native ./sort
    "$CANGJIE_HOME/bin/cjc" --import-path "$modules" -L"$modules/std" generic-bubble-sort.erased.cj ordering.erased.cj "$generic_client" -o generic
    run_native ./generic
    "$CANGJIE_HOME/bin/cjc" --no-prelude "${core[@]}" reverse.erased.cj returns.erased.cj "$client" \
        -lcangjie-std-coreFFI -o clients
    run_native ./clients
)

cat > "$work/main.cj" <<'CJ'
main() {
    println(preserve(9223372036854775807, 42))
    println(preserve(-9223372036854775808, 42))
    println(nested())
    println(countUp(0, true))
    println(countUp(9, true))
    println(countUp(9, false))
    println(canAdvance(0))
    println(canAdvance(9223372036854775807))
    println(arithmeticUpdates(-7))
    println(arithmeticUpdates(7))
    println(arithmeticUpdates(-9223372036854775808))
    println(minRemainder(-9223372036854775808))
}
CJ
source_file=$PWD/examples/arithmetic.cj
(
    cd "$work"
    for input in "$source_file" arithmetic.cj; do
        "$CANGJIE_HOME/bin/cjc" --import-path "$modules" -L"$modules/std" --int-overflow throwing "$input" main.cj -o run
        actual=$(run_native ./run)
        [[ $actual == $'9223372036854775807\n-9223372036854775808\n42\n3\n9\n3\ntrue\nfalse\n1\n-2\n2\n0' ]] ||
            { echo "unexpected output from $input: $actual" >&2; exit 1; }
    done
)
echo 'Original and regenerated Cangjie agree on Int64 bounds, branches and loops.'

# Corrupt the typed boundary independently of Cangjie semantic analysis.
sed 's/"returnType": "Int64"/"returnType": "Bool"/g' "$work/arithmetic.fcj.json" > "$work/mistyped.json"
if "${java[@]}" fcj.Main "$work/mistyped.json" "$work/bad.cj" "$work/bad.vpr" 2> "$work/error"; then
    echo 'accepted an Int64 expression as a Bool return value' >&2
    exit 1
fi
grep -F 'expected Bool, got Int64' "$work/error"

reject() {
    echo "$1" > "$work/bad.cj"
    if build/cj2fcj "$work/bad.cj" > "$work/bad.json" 2> "$work/error"; then
        echo "unexpectedly accepted: $1" >&2
        exit 1
    fi
    test ! -s "$work/bad.json"
    grep -F "$2" "$work/error" || { cat "$work/error" >&2; exit 1; }
}
reject $'import formal.*\nfunc wrong(): Unit {}' 'expected a single contracted class import'
reject 'func bad(): Int64 { true }' 'Cangjie compilation failed'
reject $'func good(): Int64 { 1 }\nfunc bad(x: Int64): Int64 { x & x }' 'unsupported:'
reject $'func bad(x: Int64): Int64 { var y = x; y &= x; y }' 'unsupported:'
reject '@OverflowWrapping func wrap(x: Int64): Int64 { x + 1 }' 'unsupported:'
reject $'func wrong(): Int64 {\n    @Invariant(false)\n    return 1\n}' 'unsupported:'
reject 'func wrong(): Int64 { return @CallProof[given a](1 + 1) }' 'unsupported:'
reject 'func wrong(): Int64 { return @CallProof[given a](wrong(); wrong()) }' 'unsupported:'
reject 'func wrong(): Int64 { return @CallProof[given a](wrong(false)) }' 'Cangjie compilation failed'
reject '@Unknown[false] func wrong(): Int64 { 1 }' 'unsupported:'
reject $'func wrong(b: Bool): Int64 {\n    return if (b) { 1 } else { 2 }\n    @Assert(false)\n}' 'proof step after explicit return'
reject $'func wrong(): Int64 {\n    return 1\n    @Assert(false)\n}' 'proof step after explicit return'

# Even unused declarations and every part of their contracts must be
# heap-independent. A permission does not license a read in @Pure.
reject '@Pure func read(c: Ref): Int { c.value }' 'heap access'
reject '@Pure func read(c: Ref): Int { unfolding state(c) in 1 }' 'predicate unfolding'
reject $'@Requires[acc(c.value)]\n@Pure func read(c: Ref): Int { 1 }' 'specification function'
reject $'@Requires[c.value > 0]\n@Pure func read(c: Ref): Int { 1 }' 'heap access'
reject $'@Ensures[perm(c.value) = 0]\n@Pure func read(c: Ref): Int { 1 }' 'specification function'
reject $'@Decreases[c.value]\n@Pure func read(c: Ref): Int { 1 }' 'heap access'
reject $'@Pure func indirect(c: Ref): Int { helper(c) }\n@Pure func helper(c: Ref): Int { c.f }' 'heap access'
reject '@Pure func dispatch(c: Ref): Int { c.read() }' 'direct specification function'
reject '@Pure func capture(): Bool { external }' "unbound name 'external'"
reject '@Pure func change(x: Int): Int { x = 1; x }' "expected '}'"
reject '@Pure func missing(x: Int): Int {}' 'expected expression'
reject '@Pure func invalid(x: Int): Bool { x + 1 }' 'expected Bool, got Int'
reject $'@Pure func f(x: Int64): Int { x }\n@Pure func f(x: UInt32): Int { x }' 'duplicate @Pure'
reject $'@Pure func f(): Int { 0 }\nfunc f(): Int64 { 1 }' 'share a name'
reject $'func run(): Int64 { 0 }\n@Pure func f(): Int { run() }' 'specification function'
reject $'@Pure func erased(): Int64 { 0 }\nfunc run(): Int64 { erased() }' 'Cangjie compilation failed'
reject $'@Pure func f(x: Int): Int { x }\n@Pure func wrong(): Int { f(false) }' 'expected Int, got Bool'
reject $'@Pure func f(x: Int): Int { x }\n@Pure func wrong(): Int { f() }' 'wrong argument count'
reject '@Pure func eq(x: Ref, y: Ref): Bool { x == y }' 'reference identity'
reject '@Pure func previous(x: Int): Int { old(x) }' 'method post-state context'
reject $'@Pure func shadow(): Int { 0 }\n@Pure func run(shadow: Int): Int { shadow() }' 'direct specification function'
reject $'@Requires[true]\n@Pure func invalid(x: Int): Int { x }\nfunc notErased(): Bool { 1 }' 'Cangjie compilation failed'

# Reject circular reasoning even when recursion passes through another
# definition's body, and reject forged references on the IR boundary.
bad_ir() {
    if "${java[@]}" fcj.Main "$work/bad.json" "$work/bad.cj" "$work/bad.vpr" 2> "$work/error"; then
        echo "accepted invalid IR, expected $1" >&2
        exit 1
    fi
    grep -F "$1" "$work/error" || { cat "$work/error" >&2; exit 1; }
    test ! -e "$work/bad.vpr"
}
jq '.functions[0].typeParameter = "E"' "$work/generic-bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'type parameter must match the generic model'
jq '(.. | objects | select(.kind == "boundCall").value) = "!="' \
    "$work/generic-bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'no bound member contract for !='
jq '(.. | objects | select(.kind == "ordering").value) = "Unknown"' \
    "$work/ordering.fcj.json" > "$work/bad.json"
bad_ir 'invalid Ordering case: Unknown'
jq '(.. | objects | select(.kind == "boundMethod").value) = ">"' \
    "$work/ordering.fcj.json" > "$work/bad.json"
bad_ir 'wrong bound member kind for >'
jq '(.model.intrinsics[] | select(.member == "operator").annotations[0].tree.children) |= [.[0], .[0]]' \
    "$work/generic-bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'result outside postcondition'
jq 'walk(if type == "object" and .kind == "intrinsic" and .args[0].type == "T" then
    {kind:"binary", type:"Bool", op:">", left:.args[0], right:.args[1]} else . end)' \
    "$work/generic-bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'invalid operands: T > T'
# A forged field read must not turn a predicate argument into independent state.
jq '(.functions[0].annotations[] | select(.name == "Requires").tree.children[1]) =
    {kind:"field",value:"contents",type:"Seq<Int>",id:.functions[0].params[0].id}' \
    "$work/bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'cannot access raw storage through a predicate'
jq '.model.predicates |= reverse' "$work/bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'expected class and struct predicate declarations'
jq '.model.associated.representation = "Seq<Bool>"' "$work/bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'invalid associated type representation'
jq '(.functions[0].annotations[] | select(.name == "Given").tree.children[0].type) = "ArrayList<Bool>.Q"' \
    "$work/bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'unknown specification type: ArrayList<Bool>.Q'
jq '(.functions[0].annotations[] | select(.name == "Ensures").tree | .. | objects |
     select(.kind == "observe").value) = "unknown"' "$work/bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'unknown static observation unknown'
jq '(.functions[0].body | .. | objects | select(.kind == "bind").children[0].type) = "Seq<Int64>"' \
    "$work/bubble-sort.fcj.json" > "$work/bad.json"
bad_ir 'witness type mismatch'
for clause in 'Requires[g(x) > 0]' 'Ensures[g(x) = result]' 'Decreases[g(x)]'; do
    printf '%s\n' "@$clause" '@Pure func f(x: Int): Int { x }' '@Pure func g(x: Int): Int { f(x) }' > "$work/cycle.cj"
    build/cj2fcj "$work/cycle.cj" > "$work/bad.json"
    bad_ir 'cyclic @Pure contract or measure'
done
jq '(.pure[] | select(.name == "twice").body.value) = "increment"' "$work/pure.fcj.json" > "$work/bad.json"
bad_ir 'unknown @Pure function increment'

# The compiler must never see proof names, and the native checker must never
# fall back to treating a malformed or unresolvable macro as opaque text.
bad_step() {
    reject $'func bad(x: Int64): Int64 {\n    '"$1"$'\n    x\n}' "$2"
}
bad_step '@Proof(fold p(); assume false)' '@Proof:'
bad_step '@Proof(inhale(true))' '@Proof:'
bad_step '@Proof(x.field = 1)' '@Proof:'
bad_step '@Proof(package (p(x) --* q(x)) { fold q(x) })' 'unsupported proof statement: package'
bad_step '@Assert(x ==> )' '@Assert:'
bad_step '@Assert(x = 0 extra)' '@Assert:'
bad_step $'@Assert(true &&\n        missing)' '3:9: @Assert: unbound name'
bad_step '@Assert(result = x)' "unbound name 'result'"
bad_step '@Assert(x)' 'expected Bool, got Int'
bad_step '@Assert(Int64.MAX > x)' 'expected Int64.Max or Int64.Min'
bad_step '@Assert(Int64.Min)' 'expected Bool, got Int'
bad_step '@Assert(unknown(x))' 'expected a specification function'
bad_step '@Assert(x + true = x)' 'expected Int, got Bool'
bad_step '@Assert(forall k: Int, k: Bool :: true)' 'duplicate quantified variable'
bad_step '@Assert(forall k: Int :: k + 1)' 'expected Bool, got Int'
bad_step '@Assert((forall k: Int :: k = x) && k = x)' "unbound name 'k'"
bad_step '@Assert(x[0] = 1)' 'indexing requires a sequence'
bad_step '@Assert(x.size = 1)' '.size requires a sequence'
bad_step '@Assert(|[x]| = 1)' 'expected expression'
bad_step '@Assert([x, true] = [])' 'expected Int, got Bool'
bad_step '@Proof(x = 2)' 'assignment requires a mutable proof local'
bad_step '@Proof(let y = x; y = 2)' 'assignment requires a mutable proof local'
bad_step '@Proof(var y = x; y = false)' 'expected Int, got Bool'
bad_step '@Proof(if (true) { let y = x }; assert y = x)' "unbound name 'y'"
bad_step $'@Proof(let y = x)\n    @Assert(y = x)' "unbound name 'y'"
bad_step $'@Assert(y > x)\n    let y = x + 1' "unbound name 'y'"
bad_step $'let y = x\n    @Assert(old(y) = x)' 'not available at entry'
reject '@Given[x: Int] func bad(x: Int64): Int64 { x }' "duplicate binding 'x'"
reject '@Given[y: Seq<Int] func bad(): Int64 { 1 }' '@Given:'
reject '@Given[y: Imaginary] func bad(): Int64 { 1 }' 'unknown specification type'
reject '@Requires[result] func bad(): Bool { true }' "unbound name 'result'"
reject '@Ensures[old(result)] func bad(): Bool { true }' 'unavailable result'
reject '@Ensures[result + 1 = 2] func bad(): Bool { true }' 'expected Int, got Bool'
reject '@Ensures[result = 1] func bad(): Unit {}' 'expected Unit, got Int'
reject '@Decreases[true] func bad(): Bool { true }' 'expected Int, got Bool'
reject '@Decreases[1,] func bad(): Bool { true }' '@Decreases:'
reject $'func bad(): Bool { while (false) {\n @Invariant(1)\n }\n true }' 'expected Bool, got Int'

bad_witness() {
    reject $'@Ensures[exists p: Int :: p > x]\nfunc f(x: Int64): Int64 {\n    '"$1"$'\n}' "$2"
}
bad_witness $'@Witness(p = p)\n    x' "unbound name 'p'"
bad_witness $'@Witness(other = x)\n    x' "unknown output witness 'other'"
bad_witness $'@Witness(p = false)\n    x' 'expected Int, got Bool'
bad_witness $'@Witness(p == x)\n    x' "expected assignment '='"
bad_witness $'@Witness(p = x, p = 1)\n    x' 'duplicate output witness'
bad_witness $'@Witness(p = x)\n    let y = x\n    y' 'expected a final return'
bad_witness $'@Witness(p = x)\n    if (x > 0) {\n        @Witness(p = x)\n        x\n    } else { x }' 'duplicate output witness'
reject $'@Ensures[true ==> (exists p: Int :: p = x)]\nfunc f(x: Int64): Int64 {\n    @Witness(p = x)\n    x\n}' "unknown output witness 'p'"

callee=$'@Given[q: Int]\n@Ensures[exists p: Int :: p = q]\nfunc f(): Int64 {\n    @Witness(p = q)\n    1\n}'
bad_call() {
    reject $'func caller(): Int64 {\n    '"$1"$'\n}\n'"$callee" "$2"
}
bad_call 'f()' 'missing ghost input'
bad_call '@CallProof[given q == 1](f())' '@CallProof:'
bad_call '@CallProof[given q = true](f())' 'expected Int, got Bool'
bad_call '@CallProof[given r = 1](f())' "unknown input 'r'"
bad_call '@CallProof[given q = 1, q = 2](f())' 'duplicate evidence'
bad_call '@CallProof[given q = 1; bind r as p](f())' "unknown bind 'r'"
bad_call '@CallProof[given q = later; bind p as later](f())' "unbound name 'later'"
bad_call $'if (true) { @CallProof[given q = 1; bind p as y](f()) }\n    @Assert(y = 1)\n    1' "unbound name 'y'"

cat > "$work/visibility.cj" <<'CJ'
@Pure private func valid(x: Int): Bool { x >= 0 }
private func localOnly(): Int64 { 1 }
internal func packageOnly(): Int64 { localOnly() }
protected func moduleOnly(): Int64 { packageOnly() }
@Ensures[valid(result)]
public func entry(): Int64 { moduleOnly() }
CJ
build/cj2fcj "$work/visibility.cj" > "$work/visibility.json"
"${java[@]}" fcj.Main "$work/visibility.json" "$work/generated.cj" "$work/visibility.vpr"
build/cj2fcj "$work/generated.cj" > "$work/visibility.roundtrip"
cmp "$work/visibility.json" "$work/visibility.roundtrip"
jq -e '.pure[0].visibility == "private" and
       [.functions[].visibility] == ["private", "internal", "protected", "public"]' "$work/visibility.json" > /dev/null

# A forward call and a quantified variable shadowing an executable local.
cat > "$work/typed.cj" <<'CJ'
@Requires[enabled && xs != []]
@Given[xs: Seq<Seq<Int64>>]
func caller(enabled: Bool): Bool {
    let n = @CallProof[given q = xs[0][0]; bind p as w](f())
    @Assert(forall n: Bool :: n ==> enabled ==> !false)
    @Assert(n = 1 + w * 2 ==> enabled == true)
    @Assert(9_223_372_036_854_775_808 > n)
    @Proof(let y = if (enabled) { w } else { n }; assert y = w)
    @Assert(/* = */ "x" != ")")
    @Assert((enabled ==> false) ==> (forall k: Int :: k = k) && enabled)
    @Assert((forall k: Int :: k = k) = (exists k: Int :: k = 0))
    @Assert(n - (w - n) = -(w + n) && (n + w) * n = +(+n))
    @Proof(var zs: Seq<Int64> = []; if (enabled) { zs = zs ++ [w] } else { }; assert zs.size >= 0)
    enabled
}
CJ
printf '%s\n' "$callee" >> "$work/typed.cj"
build/cj2fcj "$work/typed.cj" > "$work/typed.json"
jq -e '
  .functions[0] as $f | .functions[1].annotations as $contracts |
  $f.body[0].value.annotations[0].tree.children as $ev |
  $f.body[1].tree as $forall | $f.body[2].tree as $implies |
  $f.annotations[1].tree.children[0].type == "Seq<Seq<Int64>>" and
  $ev[0].id == $contracts[0].tree.children[0].id and
  $ev[1].id == $contracts[1].tree.children[0].id and
  $forall.children[0].id != $f.body[0].id and
  $forall.children[1].children[0].id == $forall.children[0].id and
  $forall.children[1].children[1].value == "==>" and
  $implies.value == "==>" and $implies.children[0].value == "=" and
  $implies.children[0].children[0].id == $f.body[0].id and
  $implies.children[0].children[1].children[1].value == "*" and
  $implies.children[0].children[1].children[1].children[0].id == $ev[1].children[0].id and
  $implies.children[1].value == "==" and
  $f.body[3].tree.children[0].value == "9223372036854775808"
' "$work/typed.json" > /dev/null
"${java[@]}" fcj.Main "$work/typed.json" "$work/typed.out.cj" "$work/typed.vpr"
build/cj2fcj "$work/typed.out.cj" > "$work/typed.roundtrip"
cmp "$work/typed.json" "$work/typed.roundtrip"

# Scala consumes the checked tree; it cannot silently discard it on bad IR.
for corrupt in '.functions[0].visibility = "unknown"' \
               '.functions[0].annotations[0].payload = "true"' \
               '.functions[0].body[1].payload = "false"' \
               'del(.functions[0].body[1].tree)' \
               '.functions[1].body[0].witnesses |= (. + .)' \
               '.functions[1].body[0].witnesses[0].tree.children[0].id = 9999' \
               'del(.functions[0].body[1].tree.children[0].id)' \
               '.functions[0].body[1].tree.type = "Int"' \
               '.functions[0].body[-1].value.id = 9999'; do
    jq "$corrupt" "$work/typed.json" > "$work/invalid.json"
    cp "$work/arithmetic.vpr" "$work/invalid.vpr"
    if "${java[@]}" fcj.Main "$work/invalid.json" "$work/output.cj" "$work/invalid.vpr" 2> "$work/error"; then
        echo "accepted corrupt IR: $corrupt" >&2
        exit 1
    fi
    test ! -e "$work/invalid.vpr"
done

diff -u examples/macros.cj "$work/macros.cj"
for example in macros pure; do
    "${java[@]}" fcj.Main --erase < "$work/$example.fcj.json" > "$work/$example.erased.cj"
    "$CANGJIE_HOME/bin/cjc" --import-path "$modules" "$work/$example.erased.cj" \
        --output-dir "$work" --output-type=staticlib -o "lib$example.a"
done
