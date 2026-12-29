// Assumptions for fully initialized buffers. Signatures from std.core's
// array_intrinsic.cj; clients must prove every unchecked index is in bounds.
package std.core

@Model
class RawArray<T> {
    @Ghost var contents: Seq<T>
}

@Requires[acc(rawArr.contents) && rawArr.contents.size <= Int64.Max]
@Ensures[acc(rawArr.contents) && rawArr.contents = old(rawArr.contents)]
@Ensures[result = rawArr.contents.size]
@Intrinsic
func arraySize<T>(rawArr: RawArray<T>): Int64

@Requires[acc(rawArr.contents) && 0 <= index && index < rawArr.contents.size]
@Ensures[acc(rawArr.contents) && rawArr.contents = old(rawArr.contents)]
@Ensures[result = rawArr.contents[index]]
@Intrinsic
func arrayGetUnchecked<T>(rawArr: RawArray<T>, index: Int64): T

@Requires[acc(rawArr.contents) && 0 <= index && index < rawArr.contents.size]
@Ensures[acc(rawArr.contents)]
@Ensures[rawArr.contents = old(rawArr.contents)[index := element]]
@Intrinsic
func arraySetUnchecked<T>(rawArr: RawArray<T>, index: Int64, element: T): Unit
