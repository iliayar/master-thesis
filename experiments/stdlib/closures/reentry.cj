// Appended to the pinned Iterator.inspect slice. Both views share one source.
class Countdown <: Iterator<Int64> {
    var left: Int64
    init(n: Int64) { left = n }

    public func next(): Option<Int64> {
        if (left == 0) { return None }
        left--
        Some(left)
    }
}

class Router {
    var current: Iterator<Int64>
    var other: Iterator<Int64>
    init(src: Iterator<Int64>) {
        current = src
        other = src
    }

    func visit(v: Int64): Unit {
        let target = current
        current = other
        other = target
        if (v > 0) {
            target.next()
            ()
        }
    }
}

func run(n: Int64, alias: Bool) {
    let src = Countdown(n)
    let router = Router(src)
    let a = src.inspect(router.visit)
    let b = src.inspect(router.visit)
    router.current = if (alias) { a } else { b }
    router.other = a
    let first = a.next()
    let back = refEq(router.current, a)
    let end = b.next()
    println("${first} ${src.left} ${back} ${end}")
}

main() {
    run(0, false)
    run(1, false)
    run(2, false)
    run(5, false)
    run(4, true)
}
