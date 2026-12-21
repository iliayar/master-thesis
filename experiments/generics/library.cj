// Proposed FormalCangjie. No main, concrete type arguments or implementations.
public class Box<T> {
    public var value: T

    @Ensures[acc(this.value) && this.value = x]
    public init(x: T) { this.value = x }

    @Requires[acc(this.value)]
    @Ensures[acc(this.value) && this.value = x && result = old(this.value)]
    public func replace(x: T): T {
        let previous = value
        value = x
        previous
    }
}

@Requires[acc(a.value, 1/2) && acc(b.value, 1/2)]
@Ensures[acc(a.value, 1/2) && acc(b.value, 1/2)
    && a.value = old(a.value) && b.value = old(b.value) && result = (a.value, b.value)]
public func readBoth<T, U>(a: Box<T>, b: Box<U>): (T, U) {
    (a.value, b.value)
}

public interface Switch {
    @Ghost type Q
    @Predicate func state(q: Q)
    @Pure static func on(q: Q): Bool

    @Given[q: Q]
    @Requires[state(q)]
    @Ensures[exists p: Q :: state(p) && on(p) = !on(q)]
    func flip(): Unit
}

@Given[q: C.Q]
@Requires[s.state(q)]
@Ensures[exists p: C.Q :: s.state(p) && C.on(p) = C.on(q)]
public func twice<C>(s: C) where C <: Object & Switch {
    @CallProof[given q = q; bind p as first](s.flip())
    @CallProof[given q = first; bind p as second](s.flip())
}
