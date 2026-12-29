set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
java=(java -XX:ActiveProcessorCount=2 -cp "$PWD/build/classes:$VIPER_JAR")
z3=$(command -v z3)

silicon() {
    "${java[@]}" -Xss16m viper.silicon.SiliconRunner --z3Exe "$z3" "$1.vpr" > "$1.log" 2>&1
}

for input in examples/arithmetic.cj examples/overflow.cj examples/macros.cj tests/spec-pass.cj tests/spec-fail.cj; do
    example=$(basename "$input" .cj)
    base=$work/$example
    build/cj2fcj "$input" > "$base.fcj.json"
    "${java[@]}" fcj.Main "$base.fcj.json" "$base.cj" "$base.vpr"
    build/cj2fcj "$base.cj" > "$base.roundtrip"
    cmp "$base.fcj.json" "$base.roundtrip"
    if silicon "$base"; then
        [[ $example != overflow && $example != spec-fail ]] &&
            grep -F 'Silicon finished verification successfully' "$base.log" || { cat "$base.log"; exit 1; }
    elif [[ $example == overflow ]]; then
        grep -F 'Silicon found 1 error' "$base.log" &&
            grep -E '\[0\] Assert might fail\. Assertion .* \+ 1 <= 9223372036854775807' "$base.log" ||
            { cat "$base.log"; exit 1; }
    elif [[ $example == spec-fail ]]; then
        # Require a verification error in each negative method; a parser
        # failure or one unrelated error must not make the suite pass.
        grep -E '^Silicon found [0-9]+ errors' "$base.log" || { tail -60 "$base.log"; exit 1; }
        awk '/^method cj_/ { name=$2; sub(/\(.*/, "", name) } { print name }' "$base.vpr" > "$work/methods"
        sed -nE 's/^  \[ *[0-9]+\].*spec-fail\.vpr@([0-9]+)\..*/\1/p' "$base.log" |
            awk 'NR==FNR { names[NR]=$1; next } { print names[$1] }' "$work/methods" - |
            sort -u > "$work/failed"
        sed -nE 's/^func (bad[A-Za-z]+)\(.*/cj_\1/p' "$input" | sort > "$work/expected"
        diff -u "$work/expected" "$work/failed" || { cat "$base.log"; exit 1; }
    else
        cat "$base.log"
        exit 1
    fi
done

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
}
CJ
source_file=$PWD/examples/arithmetic.cj
(
    cd "$work"
    for input in "$source_file" arithmetic.cj; do
        "$CANGJIE_HOME/bin/cjc" --int-overflow throwing "$input" main.cj -o run
        # The Nix SDK's interpreter and the shell's RUNPATH may use different glibc versions.
        if [[ -n ${NIX_CC:-} ]]; then
            loader=$(patchelf --print-interpreter run)
            actual=$(LD_LIBRARY_PATH="${loader%/*}:$LD_LIBRARY_PATH" ./run)
        else
            actual=$(./run)
        fi
        [[ $actual == $'9223372036854775807\n-9223372036854775808\n42\n3\n9\n3\ntrue\nfalse' ]] ||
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
reject 'func bad(): Int64 { true }' 'Cangjie compilation failed'
reject $'func good(): Int64 { 1 }\nfunc bad(x: Int64): Int64 { x * x }' 'unsupported:'
reject '@OverflowWrapping func wrap(x: Int64): Int64 { x + 1 }' 'unsupported:'
reject $'func wrong(): Int64 {\n    @Invariant(false)\n    return 1\n}' 'unsupported:'
reject 'func wrong(): Int64 { return @CallProof[given a](1 + 1) }' 'unsupported:'
reject 'func wrong(): Int64 { return @CallProof[given a](wrong(); wrong()) }' 'unsupported:'
reject 'func wrong(): Int64 { return @CallProof[given a](wrong(false)) }' 'Cangjie compilation failed'
reject '@Unknown[false] func wrong(): Int64 { 1 }' 'unsupported:'
reject $'func wrong(b: Bool): Int64 {\n    return if (b) { 1 } else { 2 }\n    @Assert(false)\n}' 'proof step after explicit return'
reject $'func wrong(): Int64 {\n    return 1\n    @Assert(false)\n}' 'proof step after explicit return'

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
bad_step '@Assert(unknown(x))' 'expected a specification function'
bad_step '@Assert(x + true = x)' 'expected Int, got Bool'
bad_step '@Assert(forall k: Int, k: Bool :: true)' 'duplicate quantified variable'
bad_step '@Assert(forall k: Int :: k + 1)' 'expected Bool, got Int'
bad_step '@Assert((forall k: Int :: k = x) && k = x)' "unbound name 'k'"
bad_step '@Assert(x[0] = 1)' 'indexing requires a sequence'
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
reject '@Decreases[true] func bad(): Bool { true }' 'expected Int, got Bool'
reject '@Decreases[1,] func bad(): Bool { true }' '@Decreases:'
reject $'func bad(): Bool { while (false) {\n @Invariant(1)\n }\n true }' 'expected Bool, got Int'

bad_witness() {
    reject $'@Ensures[exists p: Int :: p > x]\nfunc f(x: Int64): Int64 {\n    '"$1"$'\n}' "$2"
}
bad_witness 'x' "missing @Witness for 'p'"
bad_witness $'@Witness(p = p)\n    x' "unbound name 'p'"
bad_witness $'@Witness(other = x)\n    x' "unknown output witness 'other'"
bad_witness $'@Witness(p = false)\n    x' 'expected Int, got Bool'
bad_witness $'@Witness(p == x)\n    x' "expected assignment '='"
bad_witness $'@Witness(p = x, p = 1)\n    x' 'duplicate output witness'
bad_witness $'@Witness(p = x)\n    let y = x\n    y' 'expected a final return'
bad_witness $'if (x > 0) {\n        @Witness(p = x)\n        x\n    } else { x }' "missing @Witness for 'p'"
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
for corrupt in 'del(.functions[0].body[1].tree)' \
               'del(.functions[1].body[0].witnesses)' \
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
formal=$PWD/../cangjie/formal.cj
(
    cd "$work"
    mkdir formal
    "$CANGJIE_HOME/bin/cjc" "$formal" --compile-macro -o formal
    "$CANGJIE_HOME/bin/cjc" --import-path formal -Lformal macros.cj --output-type=staticlib -o libmacros.a
)
