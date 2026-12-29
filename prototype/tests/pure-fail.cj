import formal.*

@Requires[0 < x]
@Pure func positive(x: Int): Int { x }

@Pure func badHelperCall(): Int { positive(0) }

func badMethodCall(): Int64 {
    @Assert(positive(0) = 0)
    0
}

@Ensures[result > x]
@Pure func badPost(x: Int64): Int64 { x }

@Ensures[result <= 4294967295]
@Pure func badUnsigned(x: UInt32): UInt32 { x }

@Pure func badIndex(xs: Seq<Int64>): Int64 { xs[0] }

@Pure func badDivision(x: Int): Int { div(x, 0) }

@Decreases[n]
@Pure func badRecursion(n: Int): Int { badRecursion(n) }

@Pure func badUnmeasured(n: Int): Int { badUnmeasured(n) }

@Decreases[n]
@Pure func badExistential(n: Int): Bool { exists m: Int :: badExistential(n) }

@Decreases[1 / 0]
@Pure func badMeasure(n: Int): Int { n }

@Pure func next(x: Int64): Int64 { x + 1 }

func badDestination(): Int64 {
    @Proof(let x: Int64 = next(9223372036854775807))
    0
}

@Ensures[result]
@Pure func badQuantifier(): Bool { forall i: UInt32 :: i >= 0 }
