enum Chain { End | Link(Node) }
enum Reply { Empty | Item(Int32) }

class Node {
    let value: Int32
    var tail: Chain

    init(value: Int32, tail: Chain) {
        this.value = value
        this.tail = tail
    }
}

// Proposed proof surface, not executable annotations. Owned(xs) recursively
// owns the node fields through End. Q owns front, back and both chains.
// Extension under test: immutable proof sequences and read-only observers.
// In the representation unit, F(End) = B(End) = []; for Link(n),
// F = [n.value] ++ F(n.tail) and B = B(n.tail) ++ [n.value].
// The public observation items(q) = F(q.front) ++ B(q.back) requires Q(q).
// Clients see the contracts of push/pop, not the body of Q or items.
class Queue {
    private var front: Chain = End
    private var back: Chain = End

    // @Ensures on construction: Q(this) && items(this) == []
    // @Requires Q(this)
    // @Ensures Q(this) && items(this) == old(items(this)) ++ [v]
    public func push(v: Int32): Unit {
        back = Link(Node(v, back))
    }

    // @Requires Owned(xs) && Owned(acc)
    // @Ensures Owned(result) && F(result) == old(B(xs) ++ F(acc))
    private func reverseOnto(xs: Chain, acc: Chain): Chain {
        match (xs) {
            case End => acc
            case Link(n) =>
                let saved = n.tail
                n.tail = acc
                reverseOnto(saved, Link(n))
        }
    }

    // @Requires Q(this); @Ensures Q(this). Let s = old(items(this)):
    // if s is empty: result == Empty && items(this) == [];
    // otherwise: result == Item(s[0]) && items(this) == s[1..].
    public func pop(): Reply {
        match (front) {
            case End =>
                front = reverseOnto(back, End)
                back = End
            case Link(_) => ()
        }
        match (front) {
            case End => Empty
            case Link(n) =>
                front = n.tail
                Item(n.value)
        }
    }
}

func show(reply: Reply): Unit {
    match (reply) {
        case Empty => println("Empty")
        case Item(v) => println("Item(${v})")
    }
}

main() {
    let q = Queue()
    show(q.pop())
    q.push(1)
    q.push(2)
    q.push(2)
    show(q.pop())
    q.push(3)
    show(q.pop())
    q.push(4)
    show(q.pop())
    show(q.pop())
    show(q.pop())
    show(q.pop())
}
