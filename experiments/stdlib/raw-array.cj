// Proposed FormalCangjie, not a cjc input. External specifications for the
// compiler-provided RawArray<T> and std.core intrinsics (runtime 1e426a3198a4).
// This example models only fully initialized buffers; == denotes logical equality.
package std.core

@Model
class RawArray<T> {
    @Ghost var contents: Seq<T>

    // Contract for the compiler's repeat initializer, not an implementation.
    @Requires[n > 0]
    @Ensures[acc(result.contents) && result.contents.size == n]
    @Ensures[forall k: Int :: 0 <= k && k < n ==> result.contents[k] == repeat]
    init(n: Int64, repeat!: T)
}

// These are std.core package functions, not methods of RawArray<T>.
@Requires[acc(rawArr.contents) && 0 <= index && index < rawArr.contents.size]
@Ensures[acc(rawArr.contents) && rawArr.contents == old(rawArr.contents) && result == rawArr.contents[index]]
@Intrinsic
func arrayGetUnchecked<T>(rawArr: RawArray<T>, index: Int64): T

@Requires[acc(rawArr.contents) && 0 <= index && index < rawArr.contents.size]
@Ensures[acc(rawArr.contents) && rawArr.contents == old(rawArr.contents)[index := element]]
@Intrinsic
func arraySetUnchecked<T>(rawArr: RawArray<T>, index: Int64, element: T): Unit

// Checked client in std.core. The three native contracts above are assumptions.
@Ensures[result == (initial, x)]
func example<T>(initial: T, x: T): (T, T) {
    let a = RawArray<T>(2, repeat: initial)
    let alias = a
    arraySetUnchecked(alias, 1, x)
    let first = arrayGetUnchecked(a, 0)
    let second = arrayGetUnchecked(a, 1)
    return (first, second)
}
