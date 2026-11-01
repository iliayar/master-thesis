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
  #answer[]
]
