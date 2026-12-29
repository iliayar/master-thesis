import formal.*

@Given[low: Int, high: Int]
@Requires[x >= 0]
@Requires[low < high]
@Ensures[exists p: Int :: p = high - low]
func ordered(x: Int64): Int64 {
    @Witness(p = high - low)
    return x
}

@Requires[x < 0]
func badCall(x: Int64): Int64 {
    return @CallProof[given low = 1, high = 2](ordered(x))
}

func badGhostOrder(): Int64 {
    return @CallProof[given high = 1, low = 2](ordered(0))
}

func badBind(): Int64 {
    let y = @CallProof[given low = 1, high = 2; bind p as width](ordered(0))
    @Assert(width = 0)
    return y
}

@Ensures[result > old(x)]
func badPost(x: Int64): Int64 {
    return x
}

@Ensures[exists p: Int :: p = x && p > x]
func badWitness(x: Int64): Int64 {
    @Witness(p = x)
    return x
}

@Ensures[exists p: Int :: p > x && p < x]
func badChoice(x: Int64): Int64 {
    @Witness(p = x + 1)
    x
}

@Ensures[exists p: Bool :: p && !p]
func badExistence(): Bool {
    @Witness(p = true)
    true
}

@Ensures[exists p: Int64 :: p = 9223372036854775808]
func badMachineWitness(): Bool {
    @Witness(p = 9223372036854775808)
    true
}

@Ensures[exists p: Int :: p > x]
func badOmittedWitness(x: Int64): Int64 {
    x
}

@Ensures[exists p: Int :: p = x + 1]
func badProposal(x: Int64): Int64 {
    @Witness(p = x)
    return x
}

func badProofAssignment(): Int64 {
    @Proof(var i: Int64 = 9223372036854775807; i = i + 1)
    0
}

@Given[history: Seq<Int64>]
func consumeHistory(): Int64 {
    0
}

func badMachineInput(): Int64 {
    @CallProof[given history = [9223372036854775808]](consumeHistory())
}

func badProofLoop(): Int64 {
    @Proof(while (true) { assert true }; assert false)
    0
}

@Decreases[n]
func badRecursion(n: Int64): Int64 {
    badRecursion(n)
}

func badAssert(x: Int64): Int64 {
    @Assert(x > 0)
    return x
}

func badProof(x: Int64): Int64 {
    @Proof(var n = x; n = n + 1; assert n = x)
    return x
}

func badInvariant(): Int64 {
    var i = 0
    while (i < 1) {
        @Invariant(i = 0)
        i = i + 1
    }
    return i
}

func badDecrease(): Int64 {
    var i = 2
    while (i > 0) {
        @Decreases(1)
        i = i - 1
    }
    return i
}

@Requires[x >= 0]
@Ensures[result = x]
func badOverflow(x: Int64): Int64 {
    return (x + 1) - 1
}

@Requires[x = 0]
func badDivision(x: Int64): Int64 {
    @Assert(if (x = 0) { 6 / x = 0 } else { true })
    return x
}

@Requires[x = 0]
func badRemainder(x: Int64): Int64 {
    @Assert(6 % x = 0)
    return x
}

@Given[xs: Seq<Int>]
func badIndex(): Int64 {
    @Assert(xs[xs.size] = 0)
    return 0
}

@Requires[x = Int64.Max]
func badProduct(x: Int64): Int64 {
    (x * 2) / 2
}

@Requires[x = Int64.Min]
func badNegation(x: Int64): Int64 {
    -x
}

@Requires[x = Int64.Min]
func badQuotient(x: Int64): Int64 {
    var y = x
    y /= -1
    return y
}

@Requires[x = 0]
func badZeroDivisor(x: Int64): Int64 {
    1 / x
}

@Requires[x = 0]
func badZeroModulus(x: Int64): Int64 {
    var y = 1
    y %= x
    return y
}

@Requires[x = 1]
func badGuardDivisor(x: Int64): Int64 {
    var i = x
    while (1 / i > 0) {
        i -= 1
    }
    return i
}

@Given[n: Int]
func badMathBound(): Int64 {
    @Assert(n <= 9223372036854775807)
    return 0
}

@Given[token: Unit, label: String]
func badString(): Bool {
    @Assert(token != () || label = "fixed")
    return true
}
