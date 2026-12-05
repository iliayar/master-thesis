// Cangjie 1.2.1: cjc experiments/sanity/source-edges.cj -o /tmp/source-edges && /tmp/source-edges
// An iterator can yield an element without the source body ever being entered.
class Counts {
    public var guards: Int64 = 0
    public var bodies: Int64 = 0
    public var lastBody: Int64 = 0
}

@OverflowWrapping
func keepWrapped(x: Int64, counts: Counts): Bool {
    counts.guards += 1
    Int32(x) == Int32.Min
}

@OverflowThrowing
func keepChecked(x: Int64, counts: Counts): Bool {
    counts.guards += 1
    Int32(x) == Int32.Min
}

func wrappedRange(first: Int64, last: Int64, counts: Counts): Unit {
    for (x in first..=last where keepWrapped(x, counts)) {
        counts.bodies += 1
        counts.lastBody = x
    }
}

func checkedRange(first: Int64, last: Int64, counts: Counts): Unit {
    for (x in first..=last where keepChecked(x, counts)) {
        counts.bodies += 1
        counts.lastBody = x
    }
}

main() {
    let wrapped = Counts()
    wrappedRange(2147483647, 2147483649, wrapped)
    println("wrapping: guards=${wrapped.guards} bodies=${wrapped.bodies} lastBody=${wrapped.lastBody}")

    let checked = Counts()
    // Harness only: distinguish an actual cast failure from an empty loop.
    try {
        checkedRange(2147483647, 2147483649, checked)
        println("throwing: normal guards=${checked.guards} bodies=${checked.bodies}")
    } catch (e: OverflowException) {
        println("throwing: OverflowException guards=${checked.guards} bodies=${checked.bodies}")
    }
}
