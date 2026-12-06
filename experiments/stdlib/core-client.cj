// SDK behavior witnesses, not a proof or a replacement for the std.core implementations.
func check(ok: Bool, claim: String): Unit {
    if (!ok) { throw Exception(claim) }
}

class Counter {
    var calls: Int64 = 0
    func count(x: Int64): Int64 { calls++; x }
}

main() {
    let absent: Option<Int64> = None
    let present: Option<Int64> = Some(7)
    let c = Counter()
    check(absent.map(c.count).isNone() && c.calls == 0, "None called transform")
    check(present.map(c.count).getOrThrow() == 7 && c.calls == 1, "Some callback or payload")
    var missing = false
    try { absent.getOrThrow() } catch (_: NoneValueException) { missing = true }
    check(missing, "wrong None outcome")
    println("Option: zero/one callback, payload 7, NoneValueException")

    let input: Array<UInt8> = [0xC3, 0xA9]
    let text = String.fromUtf8(input)
    input[1] = 0xA8
    let output = text.toArray()
    output[0] = 0
    check(text.size == 2 && text.toRuneArray().size == 1, "byte vs rune length")
    check(text.get(0) == Some(0xC3u8) && text.get(1) == Some(0xA9u8), "expected isolated bytes")
    check(text.get(-1).isNone() && text.get(2).isNone(), "out-of-bounds get")
    println("String: two bytes, one rune, both safe copies isolated")

    let a: Array<Int64> = [10, 20, 30, 40]
    let view = a[1..3]
    let separate = view.clone()
    view[0] = 21
    check(a[1] == 21 && separate[0] == 20, "view vs clone")
    view.copyTo(a, 0, 0, 2)
    check(a[0] == 21 && a[1] == 30 && a[2] == 30 && a[3] == 40, "left overlap or frame")
    a.copyTo(a, 0, 1, 3)
    check(a[0] == 21 && a[1] == 21 && a[2] == 30 && a[3] == 30, "right overlap or frame")
    a.copyTo(a, -1, 100, 0)
    println("Array: view aliases, clone independent, both overlap directions, empty copy returns")
}
