@Pure(Requires[k >= 0]
Decreases[k]
func powRec(n: Int, k: Int): Int { if (k == 0) { 1 } else { n * powRec(n, k - 1) } })

@Pure(Requires[b > 0 && h >= 0]
Ensures[result && powRec(b, 2 * h) = powRec(b * b, h) && powRec(b, 2 * h + 1) = b * powRec(b * b, h) && powRec(b * b, h) >= 1 && (h > 0 ==> powRec(b * b, h) >= b * b)]
Decreases[h]
private func squarePower(b: Int, h: Int): Bool { h = 0 || squarePower(b, h - 1) })

@Requires[nInit > 0 && kInit >= 0 && nInit < 9223372036854775807 && kInit < 9223372036854775807 && powRec(nInit, kInit) < 9223372036854775807]
@Ensures[result = powRec(nInit, kInit)]
public func pow(nInit: Int64, kInit: Int64): Int64 {
    var k: Int64 = kInit
    var n: Int64 = nInit
    var r: Int64 = 1
    while (k > 0) {
        @Invariant(k >= 0 && n > 0 && r > 0)
        @Invariant(r * powRec(n, k) = powRec(nInit, kInit))
        @Invariant(powRec(nInit, kInit) < 9223372036854775807)
        @Decreases(k)
        @Assert(k = 2 * (k / 2) + k % 2 && (k % 2 = 0 || k % 2 = 1))
        @Assert(squarePower(n, k / 2))
        if ((k % 2) == 1) {
            @Assert(r * n * powRec(n * n, k / 2) = powRec(nInit, kInit))
            @Assert(r * n <= powRec(nInit, kInit))
            r *= n
        }
        @Assert(r * powRec(n * n, k / 2) = powRec(nInit, kInit))
        k /= 2
        if (k > 0) {
            @Assert(n * n <= powRec(n * n, k) && powRec(n * n, k) <= powRec(nInit, kInit))
            n *= n
        }
    }
    return r
}
