package std.core

// Native test driver only. Each argument is a whole array, not a slice.
func checkSort(input: Array<Int64>, expected: Array<Int64>) {
    bubbleSort(input.rawptr)
    for (i in 0..input.size) {
        if (input[i] != expected[i]) { throw Exception("wrong element") }
    }
    if (reverseInPlace(input.rawptr) != input.size / 2) { throw Exception("wrong swap count") }
    for (i in 0..input.size) {
        if (input[i] != expected[input.size - 1 - i]) { throw Exception("wrong reverse") }
    }
}

main() {
    let cells: Array<Int64> = [4, 9]
    let returned = writeThroughAlias(cells.rawptr, 23)
    arraySetUnchecked(returned, 1, 17)
    if (cells[0] != 23 || cells[1] != 17) { throw Exception("lost write or returned a different array") }
    checkSort([], [])
    checkSort([3], [3])
    checkSort([1, 2, 2, 4], [1, 2, 2, 4])
    checkSort([4, 3, 2, 1], [1, 2, 3, 4])
    checkSort([9223372036854775807, 0, -9223372036854775808, 0, -5],
              [-9223372036854775808, -5, 0, 0, 9223372036854775807])
    println("native sort and reverse passed")
}
