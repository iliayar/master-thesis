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
    Agreed: the compatibility rule and failure policy need not be detailed in
    the abstract. Your “as much as possible” qualification is consistent with
    minimizing dependent-proof changes rather than guaranteeing their
    elimination. This is a hypothesis whose effectiveness belongs in Evaluation
    (R1.1), not a resolved compatibility result.

    When writing the contract-maintenance part of Implementation, define when
    an old caller contract remains valid and what happens when compatibility
    cannot be established: dependent re-verification/repair, rejection of the
    change, or a user-approved contract revision. A failed attempt to prove
    compatibility need not mean that the change is actually incompatible.
    Keep the explanation at the level of obligations and workflow, consistent
    with this document's exclusion of implementation details. No choice among
    these policies has been inferred from your answer.
  ]
  #answer[]
]
