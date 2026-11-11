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
    *Trusted packages: distinguish body verification from call obligations.*
    The revised subset lets the user specify that package contracts “skip
    verification stage”. The experimental trust decision in R1.3 remains
    accepted; clarify what is skipped. Trust may replace proving that the
    package implementation satisfies its contract. It must not remove the
    obligation for a verified caller to establish the callee's preconditions
    and required permissions before relying on its postcondition.
    For example, trusting a function with `requires x > 0` does not authorize
    a verified caller to invoke it with `x = 0`. The opt-out remains user-owned,
    not a repair action the agent can take. This clarifies the already accepted
    trust boundary rather than requiring proof of the unsupported package.
  ]
  #answer[]
]
