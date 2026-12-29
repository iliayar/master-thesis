func preserve(x: Int64, y: Int64): Int64 {
    x + (y - y)
}

func answer(): Int64 {
    return 45 - 3
}

func nested(): Int64 {
    preserve(answer(), answer())
}

func countUp(start: Int64, enabled: Bool): Int64 {
    let limit = 3
    var current = start
    if (enabled) {
        while (current < limit) {
            current = current + 1
        }
    } else {
        current = limit
    }
    current
}

func canAdvance(x: Int64): Bool {
    if (x < 9223372036854775807) {
        x + 1 > x
    } else {
        false
    }
}

func arithmeticUpdates(x: Int64): Int64 {
    var r = x % 10
    r *= 2
    r += 2
    r -= 1
    r /= -3
    r %= 3
    return r
}

func minRemainder(x: Int64): Int64 {
    x % -1
}
