import std.collection.ArrayList

@Given[q: ArrayList<Bool>.Q]
func badSize(a: ArrayList<Bool>): Int64 { @CallProof[given q = q](a.size) }

@Given[q: ArrayList<Bool>.Q]
@Requires[a.state(q) && ArrayList<Bool>.contents(q) = [false]]
func badSnapshot(a: ArrayList<Bool>): Bool {
    @CallProof[given q = q; bind r as next](a[0] = true)
    @CallProof[given q = q](a[0])
}

@Given[q: ArrayList<Bool>.Q]
@Requires[a.state(q)]
@Ensures[a.state(q) && result.state(q)]
func badDuplicatePermission(a: ArrayList<Bool>): ArrayList<Bool> { a }

@Given[q: ArrayList<Bool>.Q]
@Requires[a.state(q)]
func badRead(a: ArrayList<Bool>): Bool { @CallProof[given q = q](a[-1]) }

@Given[q: ArrayList<Bool>.Q]
@Requires[a.state(q)]
func badWrite(a: ArrayList<Bool>): Unit {
    let n = @CallProof[given q = q](a.size)
    @CallProof[given q = q](a[n] = true)
}

@Given[q: ArrayList<Bool>.Q]
@Requires[a.state(q) && 0 < ArrayList<Bool>.contents(q).size]
func badUpdate(a: ArrayList<Bool>): Unit {
    @CallProof[given q = q; bind r as next](a[0] = true)
    @Assert(ArrayList<Bool>.contents(next)[0] = false)
}

// Equal observations do not imply equal abstract witnesses.
@Given[q: ArrayList<Bool>.Q, other: ArrayList<Bool>.Q]
@Requires[a.state(q) && ArrayList<Bool>.contents(q) = ArrayList<Bool>.contents(other)]
@Ensures[q = other]
func badIdentity(a: ArrayList<Bool>): Unit {}
