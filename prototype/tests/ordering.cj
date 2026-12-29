package sorting

import std.collection.ArrayList

@Given[q: ArrayList<T>.Q]
@Requires[a.state(q) && 2 <= ArrayList<T>.contents(q).size]
@Ensures[a.state(q) && result = ArrayList<T>.contents(q)[0].compare(ArrayList<T>.contents(q)[1])]
public func firstPair<T>(a: ArrayList<T>): Ordering where T <: Comparable<T> {
    let x = @CallProof[given q = q](a[0])
    let y = @CallProof[given q = q](a[1])
    let comparison = x.compare(y)
    let ordered = x <= y
    @Assert(ordered = (comparison = Ordering.LT || comparison = Ordering.EQ))
    @Assert(ordered = !(x > y))
    @Assert((x == y) = (comparison = Ordering.EQ))
    comparison
}
