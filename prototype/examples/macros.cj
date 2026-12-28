import formal.*

@Given[history: Seq<Int>]
@Requires[0 <= x && x < 10]
@Ensures[result = old(x) + 1]
@Decreases[10 - x]
func advance(x: Int64): Int64 {
    return x + 1
}

func run(start: Int64): Int64 {
    var i: Int64 = start
    while (i < 9) {
        @Invariant(0 <= i && i <= 10)
        @Invariant(forall k: Int :: 0 <= k && k < i ==> seen(k))
        @Decreases(10 - i)
        @Assert(i < 9)
        i = @CallProof[given history = afterFirst](advance(@CallProof[given history = before; bind h as afterFirst](advance(i))))
        @Assert(i <= 10)
    }
    return i
}
