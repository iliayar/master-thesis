package std.core

import formal.*

// Number of occurrences in the first n positions, not just membership.
@Requires[0 <= n && n <= xs.size]
@Decreases[n]
@Pure func occurrences(xs: Seq<Int>, n: Int, key: Int): Int {
    if (n = 0) { 0 } else {
        occurrences(xs, n - 1, key) + (if (xs[n - 1] = key) { 1 } else { 0 })
    }
}

// key is arbitrary and erased. The same execution preserves the count of
// every value, including values repeated in the input.
@Given[key: Int]
@Requires[acc(a.contents) && a.contents.size <= Int64.Max]
@Ensures[acc(a.contents) && a.contents.size = old(a.contents).size]
@Ensures[forall p: Int, q: Int :: 0 <= p && p < q && q < a.contents.size ==> a.contents[p] <= a.contents[q]]
@Ensures[occurrences(a.contents, a.contents.size, key) = occurrences(old(a.contents), old(a.contents).size, key)]
func bubbleSort(a: RawArray<Int64>): Unit {
    let n = arraySize(a)
    var limit = n
    while (limit > 1) {
        var j: Int64 = 0
        while (j < limit - 1) {
            let left = arrayGetUnchecked(a, j)
            let right = arrayGetUnchecked(a, j + 1)
            if (left > right) {
                arraySetUnchecked(a, j, right)
                arraySetUnchecked(a, j + 1, left)
            }
            j = j + 1
        }
        limit = limit - 1
    }
}
