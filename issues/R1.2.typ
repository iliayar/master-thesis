#let history(options, answer, followup) = [
  *When is adapting a changed contract to the old contract actually possible?*
  For the value-only case, an unchanged caller relying on an old contract needs
  the replacement to accept every previously allowed input and preserve every
  promised outcome. For example, changing a precondition from `x >= 0` to `x > 0`
  breaks a caller passing zero; no proof-only adaptation fixes that behavior.
  State the compatibility obligation (including effects once classes exist)
  and what happens when it fails.
  #options[
    + Preserve a stable public contract and repair only internal proofs; reject
      incompatible changes unless the user explicitly revises the contract.
    + Permit contract evolution and invalidate the affected dependent proofs;
      avoiding dependent repair is then conditional, not universal.
  ]
  #answer[I also don't think this is a question for abstract, but more for the implementation. Regarding the question I've added "as much as possible". Off-course we cannot fix any dependent proof when contracts changes, but we gonna try to minimize it. This is actually hypothesis we gonna test]
  #followup[
    *Deferred to Implementation — open, nonblocking.*
    Agreed: not an abstract question. “As much as possible” means minimizing
    dependent-proof changes, not eliminating them; whether it works is an
    Evaluation hypothesis (R1.1).

    Implementation must define when an old caller contract remains valid and
    what happens otherwise: dependent re-verification/repair, rejecting the
    change, or a user-approved contract revision. Failing to prove
    compatibility does not show the change is incompatible. No policy has been
    chosen yet.
  ]
  #answer[]
]
