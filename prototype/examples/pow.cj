import formal.*

@Requires[k >= 0]
@Decreases[k]
@Pure func powRec(n: Int64, k: Int64): Int64 {
    if (k == 0) {
        1
    } else {
        n * powRec(n, k - 1)
    }
}

@Requires[nInit > 0 && kInit >= 0 && nInit < Int64.Max && kInit < Int64.Max && powRec(nInit, kInit) < Int64.Max]
@Ensures[result = powRec(nInit, kInit)]
public func pow(nInit: Int64, kInit: Int64): Int64 {
    var k = kInit
    var n = nInit
    var r = 1
    while (k > 0) {
        if (k % 2 == 1) {
            r *= n
        }
        k /= 2;
        
        if (k > 0) {
            n *= n
        }
    }
    return r
}
