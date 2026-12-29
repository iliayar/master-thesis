package std.core

// Native test driver only. Each argument is a whole array, not a slice.
func checkReverse(input: Array<Int64>) {
    let expected = input.clone()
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
    checkReverse([])
    checkReverse([3])
    checkReverse([1, 2, 2, 4])
    checkReverse([4, 3, 2, 1])
    checkReverse([9223372036854775807, 0, -9223372036854775808, 0, -5])
    println("native array alias and reverse passed")
}
