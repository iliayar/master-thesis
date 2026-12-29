package std.core

import formal.*

// A second reference names the same storage. There is only one permission.
@Requires[acc(a.contents) && a.contents.size <= Int64.Max]
@Ensures[acc(a.contents) && a.contents.size = old(a.contents).size]
@Ensures[forall k: Int :: 0 <= k && k < a.contents.size ==> a.contents[k] = old(a.contents)[a.contents.size - 1 - k]]
@Ensures[2 * result <= a.contents.size && a.contents.size <= 2 * result + 1]
func reverseInPlace(a: RawArray<Int64>): Int64 {
    let alias = a
    let n = arraySize(a)
    var i: Int64 = 0
    while (i < n - 1 - i) {
        @Invariant(acc(a.contents) && a.contents.size = n && n = old(a.contents).size)
        @Invariant(0 <= i && 2 * i <= n)
        @Invariant(forall k: Int :: i <= k && k < n - i ==> a.contents[k] = old(a.contents)[k])
        @Invariant(forall k: Int :: 0 <= k && k < n && (k < i || n - i <= k) ==> a.contents[k] = old(a.contents)[n - 1 - k])
        @Decreases(n - 2 * i)
        let j = n - 1 - i
        let left = arrayGetUnchecked(a, i)
        let right = arrayGetUnchecked(alias, j)
        arraySetUnchecked(alias, i, right)
        arraySetUnchecked(a, j, left)
        i = i + 1
    }
    return i
}
