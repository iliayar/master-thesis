#let history(options, answer, followup) = [
  *Can generated “technical” contracts change what is being proved?*
  Protecting the text of a user postcondition is insufficient if the LLM can add
  `requires false`, strengthen its precondition to exclude failing inputs, or
  weaken a helper's contract without invalidating callers. Such a proof may
  succeed while no longer establishing the user's intended claim.
  Which generated annotations are merely proof aids, which change the accepted
  interface, and what must be proved before each is accepted? Include entry
  points without verified callers and contracts for external or bodyless code.
  #options[
    + Keep public assumptions and guarantees user-controlled; generated helper
      contracts require verified bodies and discharge at every relevant call.
    + Allow inferred public contracts only as proposals requiring explicit user
      approval before they become part of the verified claim.
  ]
  #followup[
    *Partially resolved — contract insertion restricted; proof rules remain.*
    Agent pre/postconditions are now restricted to functions without
    user-required contracts. This excludes directly adding a stronger
    precondition to a function whose contract is user-owned.
    The remaining policy must cover inferred helpers and entry points without
    such contracts: generated helper contracts need verified bodies and
    discharged caller obligations, while an inferred entry precondition must
    not silently narrow the claimed input domain. For example, `requires false`
    can make an otherwise unconstrained entry point vacuously verified.

    *Trusted packages: package opt-out clarified; caller obligations remain.*
    The revised subset now explicitly opts the package out of verification
    and treats its contracts as user-defined axioms. This resolves the earlier
    ambiguity about what is skipped, consistently with the experimental trust
    decision in R1.3.

    The original contract-safety question remains: using a trusted contract
    must still require a verified caller to establish the callee's
    preconditions and required permissions before relying on its postcondition.
    Trusting a function with `requires x > 0` does not authorize a verified
    caller to invoke it with `x = 0`. The opt-out remains user-owned, not a
    repair action the agent can take. No proof of the unsupported package
    implementation is requested.
  ]
  #answer[]
]
