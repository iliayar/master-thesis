import formal.*

@Requires[0 <= x && x < 10]
@Ensures[result = old(x) + 1]
func increment(x: Int64): Int64 {
    return x + 1
}

@Requires[0 <= start && start <= 10]
@Ensures[result = 10]
func countToTen(start: Int64): Int64 {
    var i = start
    while (i < 10) {
        @Invariant(0 <= i && i <= 10)
        @Decreases(10 - i)
        i = increment(i)
    }
    @Assert(i = 10)
    return i
}

@Given[low: Int, high: Int]
@Requires[low < high]
@Ensures[result = x]
@Ensures[exists p: Int :: p = low && p < high]
@Ensures[exists q: Int :: q = high]
func endpoints(x: Int64): Int64 {
    @Witness(q = high, p = low)
    return x
}

@Ensures[result = x]
func bindEndpoints(x: Int64): Int64 {
    let y = @CallProof[given high = x + 1, low = x; bind q as upper, p as lower](endpoints(x))
    @Assert(lower = y && upper = y + 1)
    return y
}

func proofBranches(x: Int64): Int64 {
    @Proof(var n: Int = x; if (x < 0) { n = -n } else { n = n + 1 }; assert n > 0)
    @Assert(9_223_372_036_854_775_807 + 1 = 9_223_372_036_854_775_808)
    return x
}

@Ensures[result = x]
@Ensures[exists p: Int :: p > x]
func greaterWitness(x: Int64): Int64 {
    x
    @Witness(p = result + 1)
}

func checkWitness(x: Int64): Int64 {
    let n = @CallProof[bind p as larger](greaterWitness(x))
    @Assert(larger > x)
    n
}

@Ensures[exists p: Int :: x > 0 ==> p = result]
func optionalWitness(x: Int64): Int64 {
    if (x > 0) {
        @Witness(p = result)
        x
    } else {
        0
    }
}

@Ensures[exists p: Int :: p > result]
func forward(x: Int64): Int64 {
    @Witness(p = fromCall)
    return @CallProof[bind p as fromCall](greaterWitness(x))
}

@Ensures[exists p: Int, q: Int :: p = result && q = old(x)]
func branchWitness(x: Int64): Int64 {
    @Witness(q = x)
    return if (x > 0) {
        let local = x - 1
        @Witness(p = local)
        local
    } else {
        @Witness(p = result)
        x
    }
}

@Given[history: Seq<Int64>]
@Requires[|history| > 0]
@Ensures[exists p: Int64 :: p = history[0]]
func machineWitness(): Bool {
    @Assert(forall k: Int64 :: k + 1 <= 9223372036854775808)
    @Witness(p = history[0])
    true
}

func readWitness(x: Int64): Bool {
    let ok = @CallProof[given history = [x]; bind p as first](machineWitness())
    @Assert(first = x)
    ok
}

func proofLoop(): Int64 {
    @Proof(var i = 3; while (i > 0) { i = i - 1 }; assert i <= 0)
    0
}

@Ensures[exists w: Int :: w = x && result = (x > 0)]
func isPositive(x: Int64): Bool {
    @Witness(w = x)
    x > 0
}

func guardEvidence(start: Int64): Int64 {
    var i = start
    while (@CallProof[bind w as seen](isPositive(i))) {
        @Assert(seen = i && i > 0)
        i = i - 1
    }
    i
}

func signedDivision(): Int64 {
    @Assert(-7 / 3 = -2 && -7 % 3 = -1)
    @Assert(7 / -3 = -2 && 7 % -3 = 1)
    @Assert(-7 / -3 = 2 && -7 % -3 = -1)
    @Assert((-21 / 3) % (9 / 3) = -1)
    return 0
}

@Requires[0 <= x && x <= 1]
func guardedDivision(x: Int64): Int64 {
    @Assert((if (x = 0) { 0 } else { 6 / x }) = 6 * x)
    @Assert(x != 0 ==> 6 % x = 0)
    return x
}

@Given[xs: Seq<Int>]
func appendValue(x: Int64): Int64 {
    @Proof(let ys = xs ++ [x]; assert |ys| = |xs| + 1; assert ys[|xs|] = x)
    @Assert(|xs| = 0 || (xs ++ [x])[0] = xs[0])
    return x
}

@Given[token: Unit, units: Seq<Unit>, label: String]
@Requires[|units| > 0 && label = "Aa"]
func ghostValues(): Bool {
    @Assert(token = () && units[0] = ())
    @Assert(label != "BB" && "" != "\0")
    @Assert("é" = "é" && "\\" != "\"")
    return true
}

@Given[rows: Seq<Seq<Unit>>]
@Requires[|rows| > 0 && |rows[0]| > 0]
@Ensures[forall i: Int :: old(i) = i]
func nestedUnits(i: Int64): Int64 {
    @Assert(rows[0][0] = ())
    i
}
