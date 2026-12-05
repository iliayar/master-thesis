import formal.*

// From the repo root: python3 experiments/stdlib/filter/formal.py (cjc on PATH).
// These macros erase annotations. The separately checked Viper encoding is in
// experiments/stdlib/filter/; this executable is not a FormalCangjie verifier.

// Closed Int64 instance of std.core.FilterIterator. Ghost Int is mathematical.
// @Given binds entry witnesses, not executable arguments. Predicate conjunction
// combines permissions; ordinary reference aliases do not duplicate them.
class Counter {
    public var calls: Int64 = 0

    @Predicate
    func state(t: Int) { acc(this.calls) && this.calls == t && 0 <= t && t <= Int64.Max }

    @Ensures[this.state(0)]
    init() {}

    @Given[t: Int]
    @Requires[this.state(t) && t < Int64.Max && x >= 0]
    @Ensures[this.state(t + 1) && result == (x % 2 == 1)]
    public func accepts(x: Int64): Bool {
        calls++
        return x % 2 == 1
    }
}

class RangeSource <: Iterator<Int64> {
    private var pos: Int64 = 0
    private let limit: Int64

    @Predicate
    func range(k: Int, n: Int) {
        acc(this.pos) && acc(this.limit) && this.pos == k && this.limit == n &&
        0 <= k && k <= n && n <= Int64.Max
    }

    @Requires[limit >= 0]
    @Ensures[this.range(0, limit)]
    init(limit: Int64) { this.limit = limit }

    @Given[k: Int, n: Int]
    @Requires[this.range(k, n)]
    @Ensures[exists j: Int :: this.range(j, n) && step(k, n, false, result, j)]
    public func next(): Option<Int64> {
        if (pos < limit) {
            let value = pos
            pos++
            return Some(value)
        }
        return None
    }
}

// boundMethod is the ghost identity of a method bound to its receiver. The
// indirect-call guarantee comes from Counter.accepts above, not from its type.
@Predicate
func countingOdd(p: (Int64) -> Bool, c: Counter) { boundMethod(p, c, Counter.accepts) }

@Predicate
func raw(i: Iterator<Int64>, k: Int, n: Int) {
    i is RangeSource && (i as RangeSource).getOrThrow().range(k, n)
}

@Ghost
func firstEligible(k: Int, filtered: Bool): Int {
    if (filtered && k % 2 == 0) { k + 1 } else { k }
}

@Predicate
func step(k: Int, n: Int, filtered: Bool, r: Option<Int64>, j: Int) {
    let x = firstEligible(k, filtered)
    if (x < n) { r == Some(x) && j == x + 1 } else { r == None && j == n }
}

@Predicate
func cursor(i: Iterator<Int64>, filtered: Bool, c: Counter, k: Int, n: Int) {
    if (filtered) {
        i is FilterIterator && (i as FilterIterator).getOrThrow().scan(c, k, n)
    } else { raw(i, k, n) }
}

// Specification of the existing SDK member, not an executable replacement or
// a trusted implementation. Both concrete next bodies must refine it.
@Protocol[std.core.Iterator<Int64>]
abstract class IntCursorProtocol {
    @Given[f: Bool, c: Counter, k: Int, n: Int, t: Int]
    @Requires[cursor(this, f, c, k, n) && c.state(t) && (!f || t + 2 * (n - k) <= Int64.Max)]
    @Ensures[exists j: Int :: cursor(this, f, c, j, n) && step(k, n, f, result, j) &&
             c.state(t + (if (f) { j - k } else { 0 }))]
    public func next(): Option<Int64>
}

class FilterIterator <: Iterator<Int64> {
    private let predicate: (Int64) -> Bool
    private let it: Iterator<Int64>

    @Predicate
    func scan(c: Counter, k: Int, n: Int) {
        acc(this.it) && acc(this.predicate) && countingOdd(this.predicate, c) && raw(this.it, k, n)
    }

    @Given[c: Counter, k: Int, n: Int]
    @Requires[raw(it, k, n) && countingOdd(predicate, c)]
    @Ensures[this.scan(c, k, n)]
    init(it: Iterator<Int64>, predicate: (Int64) -> Bool) {
        this.it = it
        this.predicate = predicate
    }

    @Given[c: Counter, k: Int, n: Int, t: Int]
    @Requires[this.scan(c, k, n) && c.state(t) && t + 2 * (n - k) <= Int64.Max]
    @Ensures[exists j: Int :: this.scan(c, j, n) && step(k, n, true, result, j) && c.state(t + j - k)]
    public func next(): Option<Int64> {
        while (let Some(value) <- it.next()) {
            // Body entry: the source has advanced; the callback has NOT run yet.
            @Invariant(acc(this.it) && acc(this.predicate) && countingOdd(this.predicate, c) &&
                (exists j: Int :: k < j && j <= n && j - 1 <= firstEligible(k, true) &&
                 raw(this.it, j, n) && c.state(t + j - k - 1)))
            @Assert(raw(it, value + 1, n) && c.state(t + value - k))
            if (predicate(value)) {
                return Some(value)
            }
        }
        return None
    }
}

extend Iterator<Int64> {
    @Given[c: Counter, k: Int, n: Int, t: Int]
    @Requires[raw(this, k, n) && countingOdd(predicate, c) && c.state(t)]
    @Ensures[cursor(result, true, c, k, n) && c.state(t)]
    public func sourceFilter(predicate: (Int64) -> Bool): Iterator<Int64> {
        return FilterIterator(this, predicate)
    }
}

main() {
    let c = Counter()
    let source: Iterator<Int64> = RangeSource(5)
    let i: Iterator<Int64> = source.sourceFilter(c.accepts)
    let alias: Iterator<Int64> = i
    @Assert(cursor(i, true, c, 0, 5) && c.state(0))
    println("initial ${c.calls}")
    let a = i.next()
    @Assert(a == Some(1) && cursor(alias, true, c, 2, 5) && c.state(2))
    println("${a} ${c.calls}")
    let b = alias.next()
    @Assert(b == Some(3) && cursor(i, true, c, 4, 5) && c.state(4))
    println("${b} ${c.calls}")
    let end = i.next()
    @Assert(end == None && cursor(alias, true, c, 5, 5) && c.state(5))
    println("${end} ${c.calls}")
    let again = alias.next()
    @Assert(again == None && cursor(i, true, c, 5, 5) && c.state(5))
    println("${again} ${c.calls}")
    let other = Counter()
    let empty: Iterator<Int64> = RangeSource(0).sourceFilter(other.accepts)
    let none = empty.next()
    @Assert(none == None && cursor(empty, true, other, 0, 0) && other.state(0))
    println("${none} ${other.calls}")
}
