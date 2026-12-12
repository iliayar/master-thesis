/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025. All rights reserved.
 * This source file is part of the Cangjie project, licensed under Apache-2.0
 * with Runtime Library Exception.
 *
 * See https://cangjie-lang.cn/pages/LICENSE for license information.
 */

// Proposed annotations for a closed trace: a pair, and inspect over that pair.
// This is not a two-element restriction on the SDK's public Iterator protocol.
// The two instances below specialize the same base contract. None = bare pair;
// Some(t) = inspecting it with an action recording in t. The caller retains
// the log permission until demand. Constructing the iterator cannot mint it.
public interface Iterable<E> {
    func iterator(): Iterator<E>
}

public abstract class Iterator<T> <: Iterable<T> {
    @Predicate func cursor(a: T, b: T, q: Int, watch: Option<Trace<T>>)
    @Given[a: T, b: T, q: Int, watch: Option<Trace<T>>]
    @Requires[cursor(a,b,q,watch) && observed(watch,a,b,q)]
    @Ensures[exists p: Int :: cursor(a,b,p,watch) && observed(watch,a,b,p) && step(a,b,q,result,p)]
    @Decreases
    public func next(): Option<T>

    @Decreases
    @Frozen
    public init() {}

    @Ensures[result = this]
    @Decreases
    @Frozen
    public func iterator(): Iterator<T> { this }
}

class InspectIterator<T> <: Iterator<T> {
    private let action: (T) -> Unit
    private let it: Iterator<T>

    // Keep evidence for the stored action. Only observed owns the log.
    @Predicate func cursor(a: T, b: T, q: Int, watch: Option<Trace<T>>) {
        acc(this.it) && this.it.cursor(a,b,q,None) && acc(this.action) &&
        match (watch) {
            case None => false
            case Some(t) => conforms(this.action, [
                args(x); Given[n: Int];
                Requires[acc(t.calls) && acc(t.last) && t.calls = n && 0 <= n && n < 9223372036854775807];
                Ensures[acc(t.calls) && acc(t.last) && t.calls = n + 1 && t.last = Some(x)];
                Decreases
            ])
        }
    }
    @Given[a: T, b: T, q: Int, t: Trace<T>]
    @ClosureContracts[action: [args(x); Given[n: Int]; Requires[acc(t.calls) && acc(t.last) && t.calls = n && 0 <= n && n < 9223372036854775807]; Ensures[acc(t.calls) && acc(t.last) && t.calls = n + 1 && t.last = Some(x)]; Decreases]]
    @Requires[it.cursor(a,b,q,None)]
    @Ensures[cursor(a,b,q,Some(t))]
    @Decreases
    init(it: Iterator<T>, action: (T) -> Unit) {
        this.it = it
        this.action = action
        @Proof(fold cursor(a,b,q,Some(t)))
    }

    // Inherits next's whole contract. Both exits witness p from it.next().
    public func next(): Option<T> {
        @Proof(unfold cursor(a,b,q,watch); fold observed(None,a,b,q))
        match (@CallProof[given a = a, b = b, q = q, watch = None; bind p as afterSource](it.next())) {
            case Some(value) =>
                @Proof(unfold observed(watch,a,b,q))
                @CallProof[given n = q](action(value))
                @Proof(fold observed(watch,a,b,afterSource); fold cursor(a,b,afterSource,watch))
                return Some(value)
            case _ => ()
        }
        @Proof(fold cursor(a,b,afterSource,watch))
        return None
    }
}

extend<T> Iterator<T> {
    @Given[a: T, b: T, q: Int, t: Trace<T>]
    @ClosureContracts[action: [args(x); Given[n: Int]; Requires[acc(t.calls) && acc(t.last) && t.calls = n && 0 <= n && n < 9223372036854775807]; Ensures[acc(t.calls) && acc(t.last) && t.calls = n + 1 && t.last = Some(x)]; Decreases]]
    @Requires[cursor(a,b,q,None)]
    @Ensures[result.cursor(a,b,q,Some(t))]
    @Decreases
    @Frozen
    public func inspect(action: (T) -> Unit): Iterator<T> {
        return @CallProof[given a = a, b = b, q = q, t = t](InspectIterator<T>(this, action))
    }
}

// Harness
@Pure func step<T>(a: T, b: T, q: Int, r: Option<T>, p: Int): Bool { (q = 0 && p = 1 && r = Some(a)) || (q = 1 && p = 2 && r = Some(b)) || (q = 2 && p = 2 && r = None) }
@Predicate func observed<T>(watch: Option<Trace<T>>, a: T, b: T, q: Int) { match (watch) { case None => true case Some(t) => acc(t.calls) && acc(t.last) && t.calls = q && ((q = 0 && t.last = None) || (q = 1 && t.last = Some(a)) || (q = 2 && t.last = Some(b))) } }

class Trace<T> {
    public var calls: Int64 = 0
    public var last: Option<T> = None
}

class PairSource<T> <: Iterator<T> {
    private let first: T
    private let second: T
    private var pos: Int64 = 0

    @Predicate func cursor(a: T, b: T, q: Int, watch: Option<Trace<T>>) { watch = None && acc(first) && first = a && acc(second) && second = b && acc(pos) && pos = q && 0 <= q && q <= 2 }
    @Ensures[cursor(a,b,0,None)]
    @Decreases
    init(a: T, b: T) {
        first = a
        second = b
        @Proof(fold cursor(a,b,0,None))
    }

    public func next(): Option<T> {
        @Proof(unfold cursor(a,b,q,watch); unfold observed(watch,a,b,q))
        // On Some, the backend folds cursor at the return edge AFTER
        // evaluating first/second. Folding before the read loses permission.
        if (pos == 0) {
            pos++
            @Proof(fold observed(watch,a,b,1))
            return Some(first)
        }
        if (pos == 1) {
            pos++
            @Proof(fold observed(watch,a,b,2))
            return Some(second)
        }
        @Proof(fold observed(watch,a,b,2); fold cursor(a,b,2,watch))
        return None
    }
}

// Printing only observes the native run; no IO contract is used in lazy.vpr.
func demo(a: Int64, b: Int64) {
    let t = Trace<Int64>()
    let source: Iterator<Int64> = PairSource<Int64>(a, b)
    let record = @Closure[args(x); Given[n: Int]; Requires[acc(t.calls) && acc(t.last) && t.calls = n && 0 <= n && n < 9223372036854775807]; Ensures[acc(t.calls) && acc(t.last) && t.calls = n + 1 && t.last = Some(x)]; Decreases]({ x: Int64 => t.calls++; t.last = Some(x) })
    let view: Iterator<Int64> = @CallProof[given a = a, b = b, q = 0, t = t](source.inspect(record))
    let alias: Iterator<Int64> = view.iterator()
    @Assert(alias = view && t.calls = 0 && t.last = None)
    println("initial ${t.calls} ${t.last}")
    @Proof(fold observed(Some(t),a,b,0))
    let one = @CallProof[given a = a, b = b, q = 0, watch = Some(t); bind p as p1](view.next())
    @Proof(unfold observed(Some(t),a,b,p1))
    @Assert(one = Some(a) && t.calls = 1 && t.last = Some(a))
    println("${one} ${t.calls} ${t.last}")
    @Proof(fold observed(Some(t),a,b,p1))
    let two = @CallProof[given a = a, b = b, q = p1, watch = Some(t); bind p as p2](alias.next())
    @Proof(unfold observed(Some(t),a,b,p2))
    @Assert(two = Some(b) && t.calls = 2 && t.last = Some(b))
    println("${two} ${t.calls} ${t.last}")
    @Proof(fold observed(Some(t),a,b,p2))
    let end = @CallProof[given a = a, b = b, q = p2, watch = Some(t); bind p as p3](view.next())
    @Proof(unfold observed(Some(t),a,b,p3))
    @Assert(end = None && t.calls = 2 && t.last = Some(b))
    println("${end} ${t.calls} ${t.last}")
    @Proof(fold observed(Some(t),a,b,p3))
    let again = @CallProof[given a = a, b = b, q = p3, watch = Some(t); bind p as p4](alias.next())
    @Proof(unfold observed(Some(t),a,b,p4))
    @Assert(again = None && t.calls = 2 && t.last = Some(b))
    println("${again} ${t.calls} ${t.last}")
}

main() {
    demo(4, 9)
}
