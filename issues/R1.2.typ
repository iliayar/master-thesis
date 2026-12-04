#let history(options, answer, followup) = [
  *When is adapting a changed contract to the old contract actually possible?*
  For an unchanged caller, the replacement must accept old inputs and
  preserve promised outcomes and effects. Strengthening `x >= 0` to `x > 0`
  breaks calls at zero. What is the compatibility check and fallback?
  #options[
    + Preserve a stable public contract and repair only internal proofs; reject
      incompatible changes unless the user explicitly revises the contract.
    + Permit contract evolution and invalidate the affected dependent proofs;
      avoiding dependent repair is then conditional, not universal.
  ]
  #answer[I also don't think this is a question for abstract, but more for the implementation. Regarding the question I've added "as much as possible". Off-course we cannot fix any dependent proof when contracts changes, but we gonna try to minimize it. This is actually hypothesis we gonna test]
  #followup[
    *Deferred to Implementation — open, nonblocking.*
    The policy belongs in Implementation, not the abstract. Minimizing
    dependent repairs is a hypothesis for R1.1, not a guarantee. Specify the
    compatibility rule (including heap effects) and whether an unproved
    change triggers rechecking/repair, rejection or user-approved revision.
    Failure to prove compatibility is not evidence of incompatibility.
  ]
  #answer[]
]
