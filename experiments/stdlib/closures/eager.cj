// Copyright (c) Huawei Technologies Co., Ltd. 2025. All rights reserved.
// Cangjie: Apache-2.0 with Runtime Library Exception, https://cangjie-lang.cn/pages/LICENSE
// std.core/array.cj @ 1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef, selected members.
// cells is a fully initialized backing snapshot; answers indexes that same backing.
// Only the Bool instance with the counting callback below is lowered in eager.vpr.
// Trust: array_intrinsic.cj:29-30, read with half permission, in bounds, terminating,
// returning the indexed element and the same permission to unchanged contents.
@ConstSafe
public struct Array<T> {
    let rawptr: RawArray<T>
    let start: Int64
    let len: Int64

    @Requires[acc(rawptr.contents, 1/2) && 0 <= start && start + len <= rawptr.contents.size && rawptr.contents.size <= Int64.Max]
    @Requires[0 <= index && index < len]
    @Ensures[acc(rawptr.contents, 1/2) && rawptr.contents = old(rawptr.contents) && result = rawptr.contents[start + index]]
    @Decreases
    @Frozen
    @OverflowWrapping
    protected unsafe func getUnchecked(index: Int64): T {
        return arrayGetUnchecked(this.rawptr, start + index)
    }

    @Given[p: Probe, cells: Seq<T>, answers: Seq<Bool>]
    @Requires[acc(rawptr.contents, 1/2) && rawptr.contents = cells && cells.size <= Int64.Max && answers.size = cells.size]
    @Requires[0 <= start && 0 <= len && start + len <= cells.size && acc(p.calls) && p.calls = 0]
    @ClosureContracts[predicate: [args(x); Given[k: Int]; Requires[acc(p.calls) && p.calls = k && 0 <= k && k < len && x = cells[start + k]]; Ensures[acc(p.calls) && p.calls = old(p.calls) + 1 && result = answers[start + k]]; Decreases]]
    @Ensures[acc(rawptr.contents, 1/2) && rawptr.contents = cells && acc(p.calls) && 0 <= p.calls && p.calls <= len]
    @Ensures[!result ==> p.calls = len]
    @Ensures[result ==> 0 < p.calls && answers[start + p.calls - 1]]
    @Ensures[forall j: Int :: 0 <= j && j < p.calls && (!result || j + 1 < p.calls) ==> !answers[start + j]]
    @Decreases
    @When[env != "ohos"]
    public func any(predicate: (T) -> Bool): Bool {
        for (i in 0..this.len) {
            @Invariant[0 <= i && i < len && acc(p.calls) && p.calls = i]
            @Invariant[acc(rawptr.contents, 1/2) && rawptr.contents = cells]
            @Invariant[forall j: Int :: 0 <= j && j < i ==> !answers[start + j]]
            @Decreases[len - i]
            if (@CallProof[given k = i](predicate(unsafe{getUnchecked(i)}))) {
                return true
            }
        }
        return false
    }
}

// SDK client
class Probe {
    var calls: Int64 = 0
}

@Requires[acc(a.rawptr.contents, 1/2) && a.rawptr.contents.size <= Int64.Max && 0 <= a.start && 0 <= a.len && a.start + a.len <= a.rawptr.contents.size]
@Requires[acc(p.calls) && p.calls = 0]
@Ensures[acc(a.rawptr.contents, 1/2) && a.rawptr.contents = old(a.rawptr.contents) && acc(p.calls) && 0 <= p.calls && p.calls <= a.len]
@Ensures[!result ==> p.calls = a.len]
@Ensures[result ==> 0 < p.calls && a.rawptr.contents[a.start + p.calls - 1]]
@Ensures[forall j: Int :: 0 <= j && j < p.calls && (!result || j + 1 < p.calls) ==> !a.rawptr.contents[a.start + j]]
@Decreases
func observe(a: Array<Bool>, p: Probe): Bool {
    let pred = @Closure[args(x); Requires[acc(p.calls) && 0 <= p.calls && p.calls < Int64.Max]; Ensures[acc(p.calls) && p.calls = old(p.calls) + 1 && result = x]; Decreases]({ x: Bool =>
        p.calls += 1
        x
    })
    return @CallProof[given p = p, cells = a.rawptr.contents, answers = a.rawptr.contents](a.any(pred))
}

// Native harness only. The final callback is deliberately outside the read-only
// source contract. A copied Array aliases the backing of an overlapping slice.
func show(a: Array<Bool>) {
    let p = Probe()
    let found = observe(a, p)
    println("${found} ${p.calls}")
}

main() {
    show(Array<Bool>())
    show([true, false, false])
    let backing = [true, false, true, false]
    show(backing.slice(1, 3))
    show([false, false, true])
    show([false, false, false])

    let source = [true, false, false, false]
    let alias = source
    let view = source.slice(1, 3)
    let p = Probe()
    let found = view.any({ x: Bool =>
        p.calls += 1
        alias[1] = true
        alias[2] = true
        x
    })
    println("alias ${found} ${p.calls} ${source[1]} ${source[2]}")
}
