// Compiled together with the pinned stdlib source slices by replay.py.
func expectTrue(b: Bool): Unit {
    if (!b) { throw Exception("unexpected library result") }
}

main() {
    let absent: Option<Option<Int64>> = None
    let empty: Option<Option<Int64>> = Some(None)
    let full: Option<Option<Int64>> = Some(Some(17))
    expectTrue(absent.sourceFlatten().isNone())
    expectTrue(empty.sourceFlatten().isNone())
    expectTrue(full.sourceFlatten().sourceGetOrThrow() == 17)
    var threw = false
    try { empty.sourceFlatten().sourceGetOrThrow() } catch (_: NoneValueException) { threw = true }
    expectTrue(threw)
    println("Option: both kinds of absence, payload, and throwing branch checked")

    let xs = LinkedList<Int64>()
    xs.reverse()
    expectTrue(xs.firstNode.isNone() && xs.lastNode.isNone() && xs.size == 0)
    let a = xs.addLast(7)
    xs.reverse()
    expectTrue(refEq(xs.firstNode.getOrThrow(), a) && refEq(xs.lastNode.getOrThrow(), a))
    expectTrue(a.prev.isNone() && a.next.isNone())
    let b = xs.addLast(9)
    let c = xs.addLast(7)
    let version = xs.version
    xs.reverse()
    expectTrue(xs.size == 3 && xs.version == version + 1)
    expectTrue(refEq(xs.firstNode.getOrThrow(), c) && refEq(xs.lastNode.getOrThrow(), a))
    expectTrue(c.prev.isNone() && refEq(c.next.getOrThrow(), b))
    expectTrue(refEq(b.prev.getOrThrow(), c) && refEq(b.next.getOrThrow(), a))
    expectTrue(refEq(a.prev.getOrThrow(), b) && a.next.isNone())
    expectTrue(a.value == 7 && b.value == 9 && c.value == 7)
    println("LinkedList: empty, singleton, and both directions with retained node handles checked")
}
