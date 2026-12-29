package sorting

import std.collection.ArrayList

func checkSort(input: Array<Int64>, expected: Array<Int64>) {
    let list = ArrayList<Int64>(input)
    bubbleSort(list)
    if (list.size != expected.size) { throw Exception("wrong size") }
    for (i in 0..list.size) {
        if (list[i] != expected[i]) { throw Exception("wrong element") }
    }
}

main() {
    checkSort([], [])
    checkSort([3], [3])
    checkSort([1, 2, 2, 4], [1, 2, 2, 4])
    checkSort([4, 3, 2, 1], [1, 2, 3, 4])
    checkSort([9223372036854775807, 0, -9223372036854775808, 0, -5],
              [-9223372036854775808, -5, 0, 0, 9223372036854775807])
    println("native ArrayList sort passed")
}
