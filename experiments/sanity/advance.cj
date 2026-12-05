// Executable input. Specification comments are transcribed by hand, not parsed by cjc.
class Cell {
    public var n: Int32
    public init(n: Int32) { this.n = n }
}

// v0 requires acc(c.n) && 0 <= c.n && c.n <= limit
//    ensures acc(c.n) && c.n >= limit
func advance(c: Cell, limit: Int32): Unit {
    while (c.n < limit) {
        c.n += 1
    }
}

// requires acc(c.n) && limit >= 0; ensures acc(c.n) && result
func fromZero(c: Cell, limit: Int32): Bool {
    c.n = 0
    advance(c, limit)
    return c.n >= limit
}

// Runtime harness only: not part of the proof claim.
main() {
    let c = Cell(99)
    println(fromZero(c, 0))
    println(c.n)
    println(fromZero(c, 3))
    println(c.n)
    c.n = Int32.Max - 1
    advance(c, Int32.Max)
    println(c.n)
}
