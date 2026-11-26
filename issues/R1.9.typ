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
    *Partially resolved — contract insertion restricted.*
    Agent pre/postconditions are now limited to functions without user
    contracts. Remaining: inferred helper contracts need verified bodies and
    discharged call obligations; an inferred entry precondition such as
    `requires false` must not silently narrow the claim. Trusted (opted-out)
    packages are user-owned assumptions, but callers must still establish
    their preconditions: trusting `requires x > 0` does not allow a call with
    `x = 0`.
  ]
  #answer[ Didn't read much, about the `requires false`: it's stated that llm cannot change contracts of function if user specified some already, so all required contracts are preserved. The agent indeed can set `requires false` on some other function, but then this functions could not be called from anywhere in this package, so it's always useless ]
  #followup[
    *Closed.*
    The modular-verification argument is accepted: a generated `requires false`
    cannot make a reachable call from a verified caller pass, because the
    caller must establish it. An unreachable call is vacuous but does not
    weaken a claim about reachable executions. The guarantee is that
    user-specified requirements hold, not that every function gets a useful
    inferred contract, so the reviewer's entry-point objection was too broad.
    No ban on `requires false` and no mandatory contract on every exported
    function is needed. The later restriction to non-public functions protects
    public functions even without user contracts.

    Generated contracts are checked against bodies, not free axioms. Trusting
    a package or released library replaces the body check only, not the
    caller's precondition and permission obligations. The public-contract
    approval alternatives above were not selected.
  ]
]
