// Concatenated after makeFloor and useFloor from #callbacks by replay.py.
@ClosureContracts[
    make: [args(a); Decreases];
    make.ret: [args(b); Pure; Ensures[result >= a && result >= b]]
]
@Ensures[result >= hi]
@Decreases
func interleave(hi: Int64, lo: Int64, make: (Int64) -> (Int64) -> Int64): Int64 {
    let first = make(hi)
    let second = make(lo)
    let v = second(lo)
    let w = first(v)
    @Assert(w >= hi && w >= v && v >= lo)
    w
}

@ClosureContracts[f: [args(x); Pure; Ensures[result >= x]]]
@Ensures[result >= 7]
@Decreases
func atSeven(f: (Int64) -> Int64): Int64 { f(7) }

@ClosureContracts[
    run: [args(f); Decreases; Ensures[result >= 7]];
    run.args[0]: [args(x); Pure; Ensures[result >= x]]
]
@Ensures[result >= 7]
@Decreases
func through(run: ((Int64) -> Int64) -> Int64): Int64 {
    let id = @Closure[args(x); Pure; Ensures[result = x]]({ x: Int64 => x })
    run(id)
}

// Restrict the storage experiment to a complete, one-element Array, not a slice.
// ownsSlot represents exclusive access to that backing slot with its arrow evidence.
@ClosureContracts[
    xs[0][0]: [args(x); Pure; Ensures[result >= x]];
    incoming: [args(x); Pure; Ensures[result >= x]]
]
@Requires[ownsSlot(xs)]
@Ensures[ownsSlot(xs) && result >= 7]
@Decreases
func replace(xs: Array<((Int64) -> Int64, Int64)>, incoming: (Int64) -> Int64): Int64 {
    let alias = xs
    alias[0] = (incoming, 7)
    let (f, n) = xs[0]
    f(n)
}

class Threshold { var v: Int64 = 0 }

// Pure does not mean stable across an external write to the read footprint.
@Decreases
func reread(): Bool {
    let box = Threshold()
    let above = @Closure[args(x); Pure; Given[t: Int64]; Requires[acc(box.v, 1/2) && box.v = t]; Ensures[result = (x > t)]]({ x: Int64 => x > box.v })
    let alias = box
    let before = @CallProof[given t = box.v](above(1))
    alias.v = 1
    let after = @CallProof[given t = box.v](above(1))
    @Assert(before && !after)
    before && !after
}

main() {
    println(useFloor(Int64.Min, Int64.Max, makeFloor))
    println(useFloor(Int64.Max, Int64.Min, makeFloor))
    println(interleave(91, -4, makeFloor))
    println(through(atSeven))
    let xs = [(makeFloor(1), 0)]
    println(replace(xs, makeFloor(22)))
    println(reread())
}
