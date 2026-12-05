class RangeSource <: Iterator<Int64> {
    private let limit: Int64
    private var pos: Int64 = 0

    init(limit: Int64) {
        this.limit = limit
    }

    public func next(): Option<Int64> {
        if (pos < limit) {
            let value = pos
            pos++
            return Some(value)
        }
        return None
    }
}

class Counter {
    public var calls: Int64 = 0

    public func accepts(x: Int64): Bool {
        calls++
        return x % 2 == 1
    }
}

func observe(value: Option<Int64>, counter: Counter): Unit {
    match (value) {
        case Some(x) => println("Some(${x}) ${counter.calls}")
        case None => println("None ${counter.calls}")
    }
}

main() {
    let counter = Counter()
    let source: Iterator<Int64> = RangeSource(5)
    let filtered: Iterator<Int64> = source.sourceFilter(counter.accepts)
    let alias: Iterator<Int64> = filtered
    println("initial ${counter.calls}")
    observe(filtered.next(), counter)
    observe(alias.next(), counter)
    observe(filtered.next(), counter)
    observe(alias.next(), counter)

    let emptyCounter = Counter()
    let empty: Iterator<Int64> = RangeSource(0).sourceFilter(emptyCounter.accepts)
    observe(empty.next(), emptyCounter)
}
