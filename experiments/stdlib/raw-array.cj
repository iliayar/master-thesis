// Proposed FormalCangjie, not a cjc input. External specifications for the
// compiler-provided RawArray<T> and std.core intrinsics (runtime 1e426a3198a4).
// This example models only fully initialized buffers; == denotes logical equality.

// T comes from the attached type. Two aliases name the same contents field.
// The approved native contracts govern its updates, not client-side ghost code.
@Ghost[RawArray<T>] var contents: Seq<T>

// Constructor specification in the external RawArray<T> scope, not an SDK body.
// repeat is a valid, initialized T. This case makes no claim about empty arrays.
@Requires[n > 0]
@Ensures[acc(result.contents) && |result.contents| == n]
@Ensures[forall k: Int :: 0 <= k && k < n ==> result.contents[k] == repeat]
init(n: Int64, repeat!: T)

@Given[s: Seq<T>]
@Requires[acc(rawArr.contents) && rawArr.contents == s && 0 <= index && index < |s|]
@Ensures[acc(rawArr.contents) && rawArr.contents == s && result == s[index]]
@Intrinsic
func arrayGetUnchecked<T>(rawArr: RawArray<T>, index: Int64): T

@Given[s: Seq<T>]
@Requires[acc(rawArr.contents) && rawArr.contents == s && 0 <= index && index < |s|]
@Ensures[acc(rawArr.contents) && rawArr.contents == s[index := element]]
@Intrinsic
func arraySetUnchecked<T>(rawArr: RawArray<T>, index: Int64, element: T): Unit

// Checked by hand lowering this body to example in raw-array.vpr. The three
// summaries above are assumptions. s at each intrinsic call is its entry contents.
@Ensures[result == (initial, x)]
func example<T>(initial: T, x: T): (T, T) {
    let a = RawArray<T>(2, repeat: initial)
    let alias = a
    arraySetUnchecked(alias, 1, x)
    let first = arrayGetUnchecked(a, 0)
    let second = arrayGetUnchecked(a, 1)
    return (first, second)
}
