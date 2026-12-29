package std.core

import formal.*

@Requires[acc(a.contents)]
@Ensures[result = a && acc(result.contents)]
@Ensures[result.contents = old(a.contents)]
func passBuffer(a: RawArray<Int64>): RawArray<Int64> {
    return a
}

@Requires[acc(a.contents) && a.contents.size > 0]
@Ensures[acc(a.contents) && a.contents = old(a.contents)[0 := x]]
func setFirst(a: RawArray<Int64>, x: Int64): Unit {
    arraySetUnchecked(a, 0, x)
}

@Requires[acc(a.contents) && a.contents.size > 0]
@Ensures[result = a && acc(result.contents)]
@Ensures[result.contents = old(a.contents)[0 := x]]
func writeThroughAlias(a: RawArray<Int64>, x: Int64): RawArray<Int64> {
    let alias = passBuffer(a)
    setFirst(alias, x)
    @Assert(a.contents[0] = x)
    passBuffer(alias)
}
