import formal.*

@Pure func sorted(xs: Seq<Int64>): Bool {
    forall i: UInt32 :: 0 < i && i < |xs| ==> xs[i - 1] <= xs[i]
}

@Requires[|xs| > 1 && sorted(xs)]
@Ensures[result >= 0]
@Pure func gap(xs: Seq<UInt32>): Int64 { xs[1] - xs[0] }

@Pure func even(x: Int): Bool { mod(x, 2) = 0 }

@Pure func zero(): Int { div(-1, 2) + 1 }

@Pure func twice(x: Int): Int { step(step(x)) }

@Ensures[result = x + 1]
@Pure func step(x: UInt32): UInt32 { x + 1 }

@Requires[n >= 0]
@Ensures[result = n]
@Decreases[n]
@Pure func count(n: Int64): Int64 {
    if (n = 0) { 0 } else { 1 + count(n - 1) }
}

@Pure func identical(a: Ref, b: Ref): Bool { a = b }

@Requires[|xs| > 0 && |xs[0]| > 0]
@Ensures[result = xs[0][0]]
@Pure func first(xs: Seq<Seq<Ref>>): Ref { xs[0][0] }

@Pure
@Ensures[exists t: Int :: t = n && result = t + 1]
func plusOne(n: Int): Int { n + 1 }

@Requires[n >= 0]
@Decreases[n]
@Pure func oddRec(n: Int): Bool { n > 0 && evenRec(n - 1) }

@Requires[n >= 0]
@Decreases[n]
@Pure func evenRec(n: Int): Bool { n = 0 || oddRec(n - 1) }

@Given[values: Seq<Int>, ref: Ref]
@Requires[|values| > 1 && sorted(values)]
@Requires[x < 9223372036854775807]
@Ensures[result = step(x)]
func increment(x: Int64): Int64 {
    @Assert(gap(values) >= 0)
    @Assert(identical(first([[ref]]), ref))
    @Assert(plusOne(0) = 1)
    @Assert(zero() = 0)
    @Assert(twice(-3) = -1 && step(9223372036854775807) = 9223372036854775808)
    @Proof(let k = count(3); assert even(k + 1))
    return x + 1
}
