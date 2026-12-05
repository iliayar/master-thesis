// Compiled in the same package as the pinned source, not the SDK ArrayDeque.
func observe(label: String, q: ArrayDeque<Int64>): Unit {
    println("${label}: size=${q.size} capacity=${q.capacity} sequence=${q.toArray()}")
}

main() {
    let q = ArrayDeque<Int64>()
    for (x in [10, 20, 30, 40]) { q.addLast(x) }
    q.removeFirst()       // head=1, tail=4; physical slot 0 was cleared.
    observe("contiguous before", q)
    q.reserve(5)          // Exactly the available space: no copy.
    observe("contiguous no growth", q)
    q.reserve(6)          // Same contents; now the contiguous copy runs.
    observe("contiguous growth", q)

    let wrapped = ArrayDeque<Int64>()
    wrapped.addFirst(80) // head=7
    wrapped.addLast(90)
    wrapped.addLast(100) // tail=2; both runs are nonempty.
    observe("wrapped before", wrapped)
    wrapped.reserve(12)  // minCapacity=15 exceeds geometric growth to 12.
    observe("wrapped growth", wrapped)

    let full = ArrayDeque<Int64>()
    for (x in 1..8) { full.addLast(x) }
    full.removeFirst()
    full.addLast(8)      // head=1, tail=0; one insertion from full.
    observe("insertion before", full)
    full.addLast(9)      // head=tail=1 during grow(full: true).
    observe("insertion growth", full)
}
