// Proposed FormalCangjie. SDK runtime 1e426a3198a4, std.core.
// Iterable creates or returns a cursor; only Iterator promises identity.
public interface Iterable<E> {
    func iterator(): Iterator<E>
}

@Pure
func record<T>(xs: Seq<T>, r: Option<T>): Seq<T> {
    match (r) {
        case Some(x) => xs ++ [x]
        case None => xs
    }
}

public abstract class Iterator<T> <: Iterable<T> {
    @Ghost type Q
    @Predicate func cursor(q: Q)
    @Pure static func done(q: Q): Bool
    @Pure static func step(q: Q, r: Option<T>, p: Q): Bool

    // Additional observations for the history contract in this study.
    @Pure static func produced(q: Q): Seq<T>
    @Pure static func leadsto(a: Q, b: Q): Bool

    @Given[q: Q]
    @Requires[cursor(q)]
    @Ensures[exists p: Q :: cursor(p) && step(q, result, p)
        && (result = None ==> done(p)) && (done(q) ==> result = None)
        && produced(p) = record(produced(q), result)
        && leadsto(q, p)
        && (forall a: Q :: leadsto(a, q) ==> leadsto(a, p))]
    public func next(): Option<T>

    @Frozen
    public init() {}

    @Ensures[result = this]
    @Decreases
    @Frozen
    public func iterator(): Iterator<T> { this }
}

// A stable view. The RawArray model supplies the field contents.
@Predicate
func readable<T>(a: Array<T>, xs: Seq<T>) {
    a.len = |xs| && a.len <= 9223372036854775807 && 0 <= a.start && (a.len > 0 ==>
        acc(a.rawptr.contents, 1/2) &&
        a.start + a.len <= |a.rawptr.contents| &&
        |a.rawptr.contents| <= 9223372036854775807 &&
        xs = a.rawptr.contents[a.start..a.start + a.len])
}

public class ArrayIterator<T> <: Iterator<T> {
    private var myData: Array<T>
    private let end: Int64
    private var myPosition: Int64

    // q = (already yielded, still to yield). Neither sequence is allocated.
    @Ghost type Q = (Seq<T>, Seq<T>)
    @Pure static func produced(q: Q): Seq<T> { q[0] }
    @Pure static func done(q: Q): Bool { |q[1]| = 0 }
    @Pure static func step(q: Q, r: Option<T>, p: Q): Bool {
        if (done(q)) {
            r = None && p = q
        } else {
            r = Some(q[1][0]) && p = (q[0] ++ [q[1][0]], q[1][1..])
        }
    }
    @Pure static func leadsto(a: Q, b: Q): Bool {
        a[0] ++ a[1] = b[0] ++ b[1] && |a[0]| <= |b[0]|
    }
    @Predicate func cursor(q: Q) {
        acc(this.myData) && acc(this.end) && acc(this.myPosition) &&
        readable(this.myData, q[0] ++ q[1]) &&
        this.end = |q[0]| + |q[1]| && this.end <= 9223372036854775807 &&
        this.myPosition = |q[0]|
    }

    @Lemma @Decreases
    @Ensures[leadsto(q, q)]
    @Ensures[step(q, r, p) ==> leadsto(q, p)]
    @Ensures[leadsto(q, p) ==> (forall a: Q :: leadsto(a, q) ==> leadsto(a, p))]
    static func history(q: Q, r: Option<T>, p: Q) {
        @Assert(!done(q) ==> q[1] = [q[1][0]] ++ q[1][1..])
    }

    @Given[xs: Seq<T>]
    @Requires[readable(data, xs)]
    @Ensures[cursor(([], xs))]
    @Frozen
    public init(data: Array<T>) {
        this.myData = data
        this.end = data.size
        this.myPosition = 0
        @Proof(unfold readable(data, xs); fold readable(data, xs); fold cursor(([], xs)))
    }

    // Inherits next's requirements, ghost input q and entire postcondition.
    @Frozen
    @OverflowWrapping
    public func next(): Option<T> {
        @Proof(unfold cursor(q))
        if (this.myPosition < this.end) {
            var v: Option<T> = Some(this.myData[this.myPosition])
            this.myPosition++
            @Proof(history(q, v, (q[0] ++ [q[1][0]], q[1][1..])))
            @Proof(fold cursor((q[0] ++ [q[1][0]], q[1][1..])))
            return v
        } else {
            @Proof(history(q, None, q); fold cursor(q))
            return None
        }
    }
}

// Client of the history contract. No ArrayIterator fields or definitions.
@Given[q: it.Q]
@Requires[it.cursor(q)]
@Ensures[exists p: it.Q :: it.cursor(p) && it.leadsto(q, p)
    && (result[0] = None ==> result[1] = None)
    && it.produced(p) = record(record(it.produced(q), result[0]), result[1])]
func pollTwice<T>(it: Iterator<T>): (Option<T>, Option<T>) {
    let alias = it.iterator()
    let first = @CallProof[given q = q; bind p as mid](it.next())
    let second = @CallProof[given q = mid; bind p as last](alias.next())
    @Assert(it.leadsto(q, last))
    return (first, second)
}
