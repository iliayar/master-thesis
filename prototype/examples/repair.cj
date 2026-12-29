import formal.*

@Requires[0 <= start && start <= 10]
@Ensures[result = 10]
public func countToTen(start: Int64): Int64 {
    var i = start
    while (i < 10) {
        i = i + 1
    }
    return i
}
