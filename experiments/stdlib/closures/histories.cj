// The three examples from research-stdlib.html#functions, plus two
// counterexamples outside the non-interference precondition. Native only.
class IsB {
    var calls: Int64 = 0
    func test(x: Rune): Bool {
        calls++
        x == r'b'
    }
}

main() {
    let absent: Option<Rune> = None
    let present: Option<Rune> = Some(r'a')
    let c = IsB()
    let a = absent.sourceFilter(c.test)
    println("${a} ${c.calls}")
    let b = present.sourceFilter(c.test)
    println("${b} ${c.calls}")

    let list = LinkedList<Rune>()
    list.addLast(r'a')
    list.addLast(r'b')
    list.addLast(r'c')
    let d = IsB()
    let kept = list.filter(d.test)
    println("${kept.size} ${kept.first} ${d.calls}")

    let e = IsB()
    let view = "abc".runes().sourceFilter(e.test)
    println("initial ${e.calls}")
    let one = view.next()
    println("${one} ${e.calls}")
    let end = view.next()
    println("${end} ${e.calls}")

    // Same callback, different order of the library's node reads.
    let xs = LinkedList<Int64>()
    let head = xs.addLast(1)
    let unlink = { _: Int64 => xs.remove(head); false }
    try { xs.filter(unlink); () } catch (_: IllegalStateException) {
        println("filter: detached node, size ${xs.size}")
    }
    let ys = LinkedList<Int64>()
    let mark = ys.addLast(1)
    try { ys.removeIf({ _: Int64 => ys.remove(mark); false }) }
    catch (_: ConcurrentModificationException) {
        println("removeIf: version mismatch, size ${ys.size}")
    }
}
