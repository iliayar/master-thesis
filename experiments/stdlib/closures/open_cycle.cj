// Appended to the pinned SDK inspect slice. Install the view before polling.
class Session <: Iterator<Int64> {
    var left: Int64
    var view: Option<Iterator<Int64>> = None
    let source: (Session) -> Option<Int64>

    init(n: Int64, f: (Session) -> Option<Int64>) {
        left = n
        source = f
    }

    public func next(): Option<Int64> { source(this) }
}

func spend(s: Session): Option<Int64> {
    if (s.left == 0) { return None }
    s.left--
    Some(s.left)
}

func peek(s: Session): Option<Int64> {
    if (s.left == 0) { return None }
    Some(s.left)
}

func again(s: Session, _: Int64): Unit {
    s.view.getOrThrow().next()
    ()
}

func split(s: Session, _: Int64): Unit {
    if (s.left > 0) {
        s.left = s.left / 2
        s.view.getOrThrow().next()
        s.view.getOrThrow().next()
        ()
    }
}

func finish(_: Session, _: Int64): Unit { () }

func run(n: Int64, f: (Session) -> Option<Int64>, action: (Session, Int64) -> Unit) {
    let s = Session(n, f)
    let view = s.inspect({ v: Int64 => action(s, v) })
    s.view = Some(view)
    let item = view.next()
    println("${item} ${s.left}")
}

main() {
    run(0, spend, again)
    run(5, spend, again)
    run(5, peek, split)
    run(5, spend, split)
    run(5, peek, finish)
}
