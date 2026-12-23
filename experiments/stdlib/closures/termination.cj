// Appended to the pinned Iterator, TakeIterator, SkipIterator and FilterIterator.
class Ones <: Iterator<Int64> {
    public func next(): Option<Int64> { Some(1) }
}

main() {
    let source: Iterator<Int64> = Ones()
    let finite = source.skip(2).take(2)
    println("${finite.next()} ${finite.next()} ${finite.next()}")
    // None inside the skip loop, before its final poll.
    println(source.take(1).skip(2).next())
    let reject = { x: Int64 => x != x }
    println(source.take(3).filter(reject).next())
    // A finite prefix, not a timeout test for a diverging call.
    let accept = { x: Int64 => x == 1 }
    println(source.filter(accept).take(1).next())
}
