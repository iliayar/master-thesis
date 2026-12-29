package sorting

import std.collection.ArrayList

@Pure(Requires[0 <= n && n <= xs.size]
Decreases[n]
func occurrences(xs: Seq<Int>, n: Int, key: Int): Int { if (n = 0) { 0 } else { occurrences(xs, n - 1, key) + if (xs[n - 1] = key) { 1 } else { 0 } } })

@Pure(func sorted(xs: Seq<Int>): Bool { forall p: Int, q: Int :: 0 <= p && p < q && q < xs.size ==> xs[p] <= xs[q] })

@Pure(Requires[0 <= i && i + 1 < xs.size && 0 <= m && m <= xs.size && ys = xs[i := xs[i + 1]][i + 1 := xs[i]]]
Ensures[result && occurrences(ys, m, key) = occurrences(xs, m, key) + if (m = i + 1) { if (xs[i + 1] = key) { 1 } else { 0 } - if (xs[i] = key) { 1 } else { 0 } } else { 0 }]
Decreases[m]
private func swapCount(xs: Seq<Int>, ys: Seq<Int>, i: Int, m: Int, key: Int): Bool { if (m = 0) { true } else { swapCount(xs, ys, i, m - 1, key) } })

@Given[before: ArrayList<Int64>.Q]
@Requires[a.state(before)]
@Ensures[exists after: ArrayList<Int64>.Q :: a.state(after) && ArrayList<Int64>.contents(after).size = ArrayList<Int64>.contents(before).size && sorted(ArrayList<Int64>.contents(after)) && (forall key: Int :: occurrences(ArrayList<Int64>.contents(after), ArrayList<Int64>.contents(after).size, key) = occurrences(ArrayList<Int64>.contents(before), ArrayList<Int64>.contents(before).size, key))]
public func bubbleSort(a: ArrayList<Int64>): Unit {
    let n: Int64 = @CallProof[given q = before](a.size)
    @Ghost var current: ArrayList<Int64>.Q = before
    @Ghost let original: Seq<Int> = ArrayList<Int64>.contents(before)
    var limit: Int64 = n
    while (limit > 1) {
        @Invariant(a.state(current))
        @Invariant(0 <= limit && limit <= n && n = original.size && ArrayList<Int64>.contents(current).size = n)
        @Invariant(forall p: Int, q: Int :: 0 <= p && p < q && limit <= q && q < n ==> ArrayList<Int64>.contents(current)[p] <= ArrayList<Int64>.contents(current)[q])
        @Invariant(forall key: Int :: occurrences(ArrayList<Int64>.contents(current), n, key) = occurrences(original, n, key))
        @Decreases(limit)
        var j: Int64 = 0
        while (j < (limit - 1)) {
            @Invariant(a.state(current))
            @Invariant(1 < limit && limit <= n && 0 <= j && j < limit && n = original.size && ArrayList<Int64>.contents(current).size = n)
            @Invariant(forall p: Int, q: Int :: 0 <= p && p < q && limit <= q && q < n ==> ArrayList<Int64>.contents(current)[p] <= ArrayList<Int64>.contents(current)[q])
            @Invariant(forall p: Int :: 0 <= p && p < j ==> ArrayList<Int64>.contents(current)[p] <= ArrayList<Int64>.contents(current)[j])
            @Invariant(forall key: Int :: occurrences(ArrayList<Int64>.contents(current), n, key) = occurrences(original, n, key))
            @Decreases(limit - j)
            let left: Int64 = @CallProof[given q = current](a[j])
            let right: Int64 = @CallProof[given q = current](a[j + 1])
            if (left > right) {
                @Ghost let prior: Seq<Int> = ArrayList<Int64>.contents(current)
                @CallProof[given q = current; bind r as mid](a[j] = right)
                @Proof(current = mid)
                @CallProof[given q = current; bind r as next](a[j + 1] = left)
                @Proof(current = next)
                @Assert(ArrayList<Int64>.contents(current) = prior[j := prior[j + 1]][j + 1 := prior[j]])
                @Assert(forall key: Int :: {occurrences(ArrayList<Int64>.contents(current), n, key)} swapCount(prior, ArrayList<Int64>.contents(current), j, n, key) && occurrences(ArrayList<Int64>.contents(current), n, key) = occurrences(prior, n, key))
            }
            j = j + 1
        }
        limit = limit - 1
    }
    @Witness(after = current)
    ()
}
