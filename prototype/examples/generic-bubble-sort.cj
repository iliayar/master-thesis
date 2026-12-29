package sorting

import std.collection.ArrayList

// Count by logical equality, not by whether the comparator ties two values.
@Requires[0 <= n && n <= xs.size]
@Decreases[n]
@Pure func occurrences<T>(xs: Seq<T>, n: Int, key: T): Int where T <: Comparable<T> {
    if (n = 0) { 0 } else {
        occurrences(xs, n - 1, key) + (if (xs[n - 1] = key) { 1 } else { 0 })
    }
}

@Pure func sorted<T>(xs: Seq<T>): Bool where T <: Comparable<T> {
    forall p: Int, q: Int :: 0 <= p && p < q && q < xs.size ==> xs[p] <= xs[q]
}

@Pure func adjacentOrdered<T>(xs: Seq<T>): Bool where T <: Comparable<T> {
    forall i: Int :: 0 <= i && i + 1 < xs.size ==>
        xs[i] <= xs[i + 1] &&
        (xs[i].compare(xs[i + 1]) = Ordering.LT || xs[i].compare(xs[i + 1]) = Ordering.EQ)
}

// Comparable supplies the operation, not the laws of a total preorder.
@Given[before: ArrayList<T>.Q]
@Requires[a.state(before)]
@Requires[forall x: T, y: T :: x > y ==> !(y > x)]
@Requires[forall x: T, y: T, z: T :: !(x > y) && !(y > z) ==> !(x > z)]
@Ensures[exists after: ArrayList<T>.Q :: a.state(after) &&
    ArrayList<T>.contents(after).size = ArrayList<T>.contents(before).size &&
    sorted(ArrayList<T>.contents(after)) &&
    adjacentOrdered(ArrayList<T>.contents(after)) &&
    (forall key: T ::
        occurrences(ArrayList<T>.contents(after), ArrayList<T>.contents(after).size, key) =
        occurrences(ArrayList<T>.contents(before), ArrayList<T>.contents(before).size, key))]
public func bubbleSort<T>(a: ArrayList<T>): Unit where T <: Comparable<T> {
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
