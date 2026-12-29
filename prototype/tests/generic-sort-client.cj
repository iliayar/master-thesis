package sorting

import std.collection.ArrayList

struct Item <: Comparable<Item> {
    let priority: Int64
    let id: Int64

    init(priority: Int64, id: Int64) {
        this.priority = priority
        this.id = id
    }

    public func compare(other: Item): Ordering {
        priority.compare(other.priority)
    }
}

main() {
    let numbers = ArrayList<Int64>([4, -2, 4, 0])
    if (firstPair(numbers) != Ordering.GT) { throw Exception("expected descending pair") }
    bubbleSort(numbers)
    if (firstPair(numbers) != Ordering.LT) { throw Exception("expected ascending pair") }
    if (numbers.size != 4 || numbers[0] != -2 || numbers[1] != 0 || numbers[2] != 4 || numbers[3] != 4) {
        throw Exception("wrong integer order or count")
    }
    let items = ArrayList<Item>()
    bubbleSort(items)
    items.add(Item(2, 1))
    items.add(Item(1, 2))
    items.add(Item(2, 3))
    bubbleSort(items)
    if (items.size != 3 || items[0].id != 2 || items[1].id != 1 || items[2].id != 3) {
        throw Exception("wrong order or lost a distinct item with equal priority")
    }
    let tied = ArrayList<Item>([items[1], items[2]])
    if (firstPair(tied) != Ordering.EQ || !(tied[0] <= tied[1])) {
        throw Exception("distinct items with equal priority must compare EQ and satisfy <=")
    }
    println("native generic ArrayList sort passed")
}
