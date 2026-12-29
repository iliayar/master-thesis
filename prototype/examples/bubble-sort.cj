package sorting

import std.collection.ArrayList

// Number of occurrences in the first n positions, not just membership.
@Requires[0 <= n && n <= xs.size]
@Decreases[n]
@Pure func occurrences(xs: Seq<Int>, n: Int, key: Int): Int {
    if (n = 0) { 0 } else {
        occurrences(xs, n - 1, key) + (if (xs[n - 1] = key) { 1 } else { 0 })
    }
}

@Pure func sorted(xs: Seq<Int>): Bool {
    forall p: Int, q: Int :: 0 <= p && p < q && q < xs.size ==> xs[p] <= xs[q]
}

@Given[before: ArrayList<Int64>.Q]
@Requires[a.state(before)]
@Ensures[exists after: ArrayList<Int64>.Q :: a.state(after) &&
    ArrayList<Int64>.contents(after).size = ArrayList<Int64>.contents(before).size &&
    sorted(ArrayList<Int64>.contents(after)) &&
    (forall key: Int ::
        occurrences(ArrayList<Int64>.contents(after), ArrayList<Int64>.contents(after).size, key) =
        occurrences(ArrayList<Int64>.contents(before), ArrayList<Int64>.contents(before).size, key))]
public func bubbleSort(a: ArrayList<Int64>): Unit {
    let n = a.size
    var limit = n
    while (limit > 1) {
        var j: Int64 = 0
        while (j < limit - 1) {
            let left = a[j]
            let right = a[j + 1]
            if (left > right) {
                a[j] = right
                a[j + 1] = left
            }
            j = j + 1
        }
        limit = limit - 1
    }
}
