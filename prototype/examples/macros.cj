import formal.*

@Given[history: Seq<Int>]
@Requires[0 <= x && x < 10]
@Ensures[result = old(x) + 1]
@Ensures[exists h: Seq<Int> :: h = history ++ [result]]
@Decreases[10 - x]
func advance(x: Int64): Int64 {
    @Witness(h = history ++ [result])
    return x + 1
}

@Given[before: Seq<Int>]
@Requires[0 <= start && start <= 10]
@Requires[forall k: Int :: 0 <= k && k < before.size ==> before[k] <= start]
func run(start: Int64): Int64 {
    var i: Int64 = start
    while (i < 9) {
        @Invariant(0 <= i && i <= 10)
        @Invariant(forall k: Int :: 0 <= k && k < before.size ==> before[k] <= i)
        @Decreases(10 - i)
        @Assert(i < 9)
        @Proof(var next: Int = i; if (i < 9) { next = i + 1; assert next < 10 })
        i = @CallProof[given history = afterFirst](advance(@CallProof[given history = before; bind h as afterFirst](advance(i))))
        @Assert(i <= 10)
    }
    return i
}

@Requires[0 <= x && x < 10]
func anchored(x: Int64): Int64 {
    @Assert(0 <= x)
    @Assert(x < 10)
    @CallProof[given history = []; bind h as afterCall](advance(x))
    @Assert(afterCall.size = 1)
    x
    @Assert(afterCall[0] = x + 1)
}
