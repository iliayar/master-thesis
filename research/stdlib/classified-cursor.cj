// Proposed FormalCangjie. @Ghost declarations are erased; Int is mathematical.
// Relevant SDK declarations with proposed annotations. iterator() below is
// inherited by both classes, not an additional ClassifiedCursor requirement.
public interface Iterable<E> {
    func iterator(): Iterator<E>
}
public abstract class Iterator<T> <: Iterable<T> {
    @Ghost type Q
    @Predicate func cursor(q: Q)
    @Ghost static func done(q: Q): Bool
    @Ghost static func step(q: Q, r: Option<T>, p: Q): Bool

    // The base-typed call needs the same token; it makes no progress promise.
    @Given[q: Q]
    @Requires[cursor(q)]
    @Ensures[exists p: Q :: cursor(p) && step(q, result, p)
        && (result == None ==> done(p)) && (done(q) ==> result == None)]
    public func next(): Option<T>

    @Frozen
    public init() {}

    // No heap permission is needed by this body. Frame the caller's cursor(q):
    // result aliases this, so the very same resource applies through either name.
    @Ensures[refEq(result, this)]
    @Terminates
    @Frozen
    public func iterator(): Iterator<T> { this }
}

@Ghost
enum Extent {
    Infinite | Finite(Int)
}

// One shared definition, not an overridable member. extent's contract below
// rules out negative input bounds. None need not decrease a finite bound.
@Ghost
func advances(a: Extent, yielded: Bool, b: Extent): Bool {
    match (a) {
        case Infinite => yielded && b == Infinite
        case Finite(n) => match (b) {
            case Infinite => false
            case Finite(m) => 0 <= n && 0 <= m && (!yielded || m < n)
        }
    }
}

public interface ClassifiedCursor<T> {
    @Ghost type Q
    @Predicate func cursor(q: Q)

    @Ghost static func done(q: Q): Bool
    @Ghost static func step(q: Q, r: Option<T>, p: Q): Bool

    @Ghost
    @Ensures[match (result) {
        case Infinite => true
        case Finite(n) => 0 <= n
    }]
    static func extent(q: Q): Extent

    @Given[q: Q]
    @Requires[cursor(q)]
    @Ensures[cursor(q) && result == (extent(q) == Infinite)]
    @Terminates
    func isInfinite(): Bool

    @Given[q: Q]
    @Requires[cursor(q)]
    @Ensures[exists p: Q :: cursor(p) && step(q, result, p)
        && advances(extent(q), result != None, extent(p))
        && (result == None ==> done(p)) && (done(q) ==> result == None)]
    @Terminates
    func next(): Option<T>
}

// Both classes bind Iterator's and ClassifiedCursor's Q, cursor, done and
// step to the same definitions. Thus a base upcast does not change ownership.
public class RandomNumbers <: Iterator<UInt32> & ClassifiedCursor<UInt32> {
    private var seed: UInt32

    @Ghost type Q = UInt32
    @Predicate func cursor(s: Q) { acc(this.seed) && this.seed == s }

    @Ghost static func extent(s: Q): Extent { Infinite }
    @Ghost static func done(s: Q): Bool { false }
    @Ghost static func advance(s: Q): UInt32 {
        UInt32((1664525 * Int(s) + 1013904223) % 4294967296)
    }
    @Ghost static func step(s: Q, r: Option<UInt32>, p: Q): Bool {
        p == advance(s) && r == Some(p)
    }

    @Ensures[cursor(initial)]
    public init(initial: UInt32) {
        this.seed = initial
    }

    @Given[s: Q]
    @Requires[cursor(s)]
    @Ensures[cursor(s) && result == true]
    @Terminates
    public func isInfinite(): Bool { true }

    @Given[s: Q]
    @Requires[cursor(s)]
    @Ensures[cursor(advance(s)) && result == Some(advance(s))]
    @Terminates
    @OverflowWrapping
    public func next(): Option<UInt32> {
        seed = 1664525u32 * seed + 1013904223u32
        return Some(seed)
    }
}

public class Forward<T, C> <: Iterator<T> & ClassifiedCursor<T>
    where C <: Object & ClassifiedCursor<T> {
    private let inner: C

    // C is bound to the same implementation model throughout this instance.
    @Ghost type Q = C.Q
    @Ghost static func extent(q: Q): Extent { C.extent(q) }
    @Ghost static func done(q: Q): Bool { C.done(q) }
    @Ghost static func step(q: Q, r: Option<T>, p: Q): Bool {
        C.step(q, r, p)
    }
    @Predicate func cursor(q: Q) { acc(this.inner) && this.inner.cursor(q) }

    @Given[q: Q]
    @Requires[source.cursor(q)]
    @Ensures[cursor(q)]
    public init(source: C) {
        this.inner = source
    }

    @Given[q: Q]
    @Requires[cursor(q)]
    @Ensures[cursor(q) && result == (extent(q) == Infinite)]
    @Terminates
    public func isInfinite(): Bool { return inner.isInfinite() }

    @Given[q: Q]
    @Requires[cursor(q)]
    @Ensures[exists p: Q :: cursor(p) && step(q, result, p)
        && advances(extent(q), result != None, extent(p))
        && (result == None ==> done(p)) && (done(q) ==> result == None)]
    @Terminates
    public func next(): Option<T> { return inner.next() }
}
