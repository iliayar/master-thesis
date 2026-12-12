/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2025. All rights reserved.
 * This source file is part of the Cangjie project, licensed under Apache-2.0
 * with Runtime Library Exception.
 *
 * See https://cangjie-lang.cn/pages/LICENSE for license information.
 */

// Proposed annotations on selected members of std.core.Option at 1e426a3198a4.
// This experiment's contract is for counting callbacks, not every use of map.
// input/output describe one application without equating unrelated T and R.
// The provider must prove that pair and the effect for the actual capture.
public enum Option<T> {
    Some(T)
    | None

    @Requires[!(this = None)]
    @Ensures[this = Some(result)]
    @Decreases
    @Frozen
    public func getOrThrow(): T {
        match (this) {
            case Some(v) => v
            case None => throw NoneValueException()
        }
    }

    @Ensures[result = (this = None)]
    @Decreases
    @Frozen
    public func isNone(): Bool {
        match (this) {
            case None => true
            case Some(_) => false
        }
    }

    @Given[owner: Counter, input: T, output: R]
    @ClosureContracts[transform: [args(x); Given[n: Int64];
        Requires[x = input && acc(owner.calls) && owner.calls = n && n < Int64.Max];
        Ensures[acc(owner.calls) && owner.calls = n + 1 && result = output]; Decreases]]
    @Requires[!(this = None) ==> this = Some(input) && acc(owner.calls) && owner.calls < Int64.Max]
    @Ensures[this = None ==> result = None]
    @Ensures[!(this = None) ==> acc(owner.calls) && owner.calls = old(owner.calls) + 1 && result = Some(output)]
    @Decreases
    public func map<R>(transform: (T) -> R): Option<R> {
        match (this) {
            case Some(v) => Some(@CallProof[given n = owner.calls](transform(v)))
            case None => None
        }
    }

    @Given[owner: Counter, input: T, keep: Bool]
    @ClosureContracts[predicate: [args(x); Given[n: Int64];
        Requires[x = input && acc(owner.calls) && owner.calls = n && n < Int64.Max];
        Ensures[acc(owner.calls) && owner.calls = n + 1 && result = keep]; Decreases]]
    @Requires[!(this = None) ==> this = Some(input) && acc(owner.calls) && owner.calls < Int64.Max]
    @Ensures[this = None ==> result = None]
    @Ensures[!(this = None) ==> acc(owner.calls) && owner.calls = old(owner.calls) + 1]
    @Ensures[keep ==> result = this]
    @Ensures[!keep ==> result = None]
    @Decreases
    public func filter(predicate: (T) -> Bool): Option<T> {
        let v = this ?? return None
        if (@CallProof[given n = owner.calls](predicate(v))) {
            return v
        }
        return None
    }
}

// check, Counter and the two map checks from ../core-client.cj.
@Requires[ok]
@Decreases
func check(ok: Bool, claim: String): Unit {
    if (!ok) { throw Exception(claim) }
}

class Counter {
    var calls: Int64 = 0
    @Requires[acc(this.calls) && this.calls < Int64.Max]
    @Ensures[acc(this.calls) && this.calls = old(this.calls) + 1 && result = x]
    @Decreases
    func count(x: Int64): Int64 { calls++; x }
}

@Decreases
func exerciseOption() {
    let absent: Option<Int64> = None
    let present: Option<Int64> = Some(7)
    let c = Counter()
    check(@CallProof[given owner = c, input = 7, output = 7](absent.map(c.count)).isNone() && c.calls == 0, "None called transform")
    check(@CallProof[given owner = c, input = 7, output = 7](present.map(c.count)).getOrThrow() == 7 && c.calls == 1, "Some callback or payload")

    let positive = @Closure[args(x); Requires[acc(c.calls) && c.calls < Int64.Max]; Ensures[acc(c.calls) && c.calls = old(c.calls) + 1 && result = (x > 0)]; Decreases]({ x: Int64 => c.calls++; x > 0 })
    let zero: Option<Int64> = Some(0)
    check(@CallProof[given owner = c, input = 7, keep = true](absent.filter(positive)).isNone() && c.calls == 1, "None called predicate")
    check(@CallProof[given owner = c, input = 0, keep = false](zero.filter(positive)).isNone() && c.calls == 2, "filter rejection")
    check(@CallProof[given owner = c, input = 7, keep = true](present.filter(positive)).getOrThrow() == 7 && c.calls == 3, "filter acceptance")
}
