package sorting

import std.collection.ArrayList

// A stable comparison alone implies neither law needed by bubble sort.
@Requires[x > y]
@Ensures[result]
@Pure func badAsymmetry<E>(x: E, y: E): Bool where E <: Comparable<E> {
    !(y > x)
}

@Requires[!(x > y) && !(y > z)]
@Ensures[result]
@Pure func badTransitivity<E>(x: E, y: E, z: E): Bool where E <: Comparable<E> {
    !(x > z)
}

// The result of the bound operator itself must still agree with its specification.
@Given[q: ArrayList<E>.Q]
@Requires[a.state(q) && 2 <= ArrayList<E>.contents(q).size]
@Ensures[a.state(q) && result = (ArrayList<E>.contents(q)[0] > ArrayList<E>.contents(q)[1])]
public func inverted<E>(a: ArrayList<E>): Bool where E <: Comparable<E> {
    @CallProof[given q = q](a[0]) > @CallProof[given q = q](a[1])
}
