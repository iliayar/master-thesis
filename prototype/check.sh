set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
java=(java -XX:ActiveProcessorCount=2 -cp "$PWD/build/classes:$VIPER_JAR")
z3=$(command -v z3)

for example in arithmetic overflow; do
    base=$work/$example
    build/cj2fcj "examples/$example.cj" > "$base.fcj.json"
    "${java[@]}" fcj.Main "$base.fcj.json" "$base.cj" "$base.vpr"
    build/cj2fcj "$base.cj" > "$base.roundtrip"
    cmp "$base.fcj.json" "$base.roundtrip"
    if "${java[@]}" viper.silicon.SiliconRunner --z3Exe "$z3" "$base.vpr" > "$base.log" 2>&1; then
        [[ $example == arithmetic ]] && grep -F 'Silicon finished verification successfully' "$base.log" || { tail -30 "$base.log"; exit 1; }
    else
        [[ $example == overflow ]] && grep -F 'Silicon found 1 error' "$base.log" &&
            grep -E '\[0\] Assert might fail\. Assertion .* \+ 1 <= 9223372036854775807' "$base.log" ||
            { tail -30 "$base.log"; exit 1; }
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
    grep -F "$2" "$work/error"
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

# Balanced Cangjie macro tokens are not necessarily valid proof syntax.
printf '%s\n' 'func bad(): Int64 {' '    @Proof(fold p(); assume false)' '    1' '}' > "$work/invalid.cj"
build/cj2fcj "$work/invalid.cj" > "$work/invalid.json"
cp "$work/arithmetic.vpr" "$work/invalid.vpr"
if "${java[@]}" fcj.Main "$work/invalid.json" "$work/output.cj" "$work/invalid.vpr" 2> "$work/error"; then
    echo 'accepted an invalid proof statement' >&2
    exit 1
fi
grep -F 'bad: @Proof payload:' "$work/error"
test ! -e "$work/invalid.vpr"

# Parsed specifications must round-trip without reaching Silicon.
build/cj2fcj examples/macros.cj > "$work/macros.json"
cp "$work/arithmetic.vpr" "$work/macros.vpr"
"${java[@]}" fcj.Main "$work/macros.json" "$work/macros.cj" "$work/macros.vpr"
test ! -e "$work/macros.vpr"
diff -u examples/macros.cj "$work/macros.cj"
build/cj2fcj "$work/macros.cj" > "$work/macros.roundtrip"
cmp "$work/macros.json" "$work/macros.roundtrip"
formal=$PWD/../cangjie/formal.cj
(
    cd "$work"
    mkdir formal
    "$CANGJIE_HOME/bin/cjc" "$formal" --compile-macro -o formal
    "$CANGJIE_HOME/bin/cjc" --import-path formal -Lformal macros.cj --output-type=staticlib -o libmacros.a
)
