package std.core

import formal.*

@Requires[acc(a.contents) && a.contents.size = 1]
func badIndex(a: RawArray<Int64>): Int64 {
    arrayGetUnchecked(a, 1)
}

@Requires[acc(a.contents) && a.contents.size = 1]
func badWrite(a: RawArray<Int64>): Int64 {
    arraySetUnchecked(a, 0 - 1, 0)
    return 0
}

func badPermission(a: RawArray<Int64>): Int64 {
    arraySize(a)
}

@Ensures[result = a]
func badAlias(a: RawArray<Int64>, b: RawArray<Int64>): RawArray<Int64> {
    return b
}

@Requires[acc(a.contents)]
@Ensures[acc(a.contents) && acc(result.contents)]
func badDuplicatePermission(a: RawArray<Int64>): RawArray<Int64> {
    a
}

@Requires[acc(a.contents) && a.contents.size = 0]
func badUnitWrite(a: RawArray<Int64>): Unit {
    arraySetUnchecked(a, 0, 3)
}

@Requires[acc(a.contents) && a.contents.size > 0 && a.contents[0] = 2]
@Ensures[acc(a.contents) && a.contents[0] = 2]
func badFrame(a: RawArray<Int64>): Int64 {
    let alias = a
    arraySetUnchecked(alias, 0, 3)
    return 0
}
