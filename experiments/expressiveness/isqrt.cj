// Proof annotations are comments for cjc; their integer arithmetic is mathematical.
// @Ensures(result == value * value)
@OverflowThrowing
private func squareWide(value: UInt32): UInt64 {
    let wide = UInt64(value)
    return wide * wide
}

// @Ensures(result * result <= x && x < (result + 1) * (result + 1))
@OverflowThrowing
public func isqrt(x: UInt32): UInt32 {
    let target = UInt64(x)
    var lo: UInt32 = 0
    var hi: UInt32 = 65536 // exclusive: 65536 squared exceeds every UInt32
    while (lo + 1 < hi) {
        // @Invariant(0 <= lo && lo + 1 < hi && hi <= 65536 && lo * lo <= x && x < hi * hi)
        let mid = (lo + hi) / 2
        // @Assert(lo < mid && mid < hi)
        let square = squareWide(mid)
        if (square <= target) {
            lo = mid
        } else {
            hi = mid
        }
    }
    return lo
}

// Runtime harness only. A strict comparison in place of <= fails on x = 1.
private func checkRoot(x: UInt32, expected: UInt32): Unit {
    let actual = isqrt(x)
    if (actual != expected) {
        throw Exception("isqrt(${x}): expected ${expected}, got ${actual}")
    }
}

main() {
    checkRoot(0, 0)
    checkRoot(1, 1)
    checkRoot(2, 1)
    checkRoot(15, 3)
    checkRoot(16, 4)
    checkRoot(17, 4)
    checkRoot(65536, 256)
    checkRoot(4294836224, 65534)
    checkRoot(4294836225, 65535)
    checkRoot(UInt32.Max, 65535)
    println("isqrt: 10 cases passed")
}
