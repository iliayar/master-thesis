#let history(options, answer, followup) = [
  *What is the acceptance condition for a complete verification run?*
  Define which bodies, contracts, and generated obligations must succeed, and
  how success is associated with the current source, dependencies, and
  specifications. A timeout, backend error, unchecked body, or stale result
  cannot establish a new verification success. Under what conditions may an
  earlier result be reused after an edit, and what happens when LLM repair
  cannot produce an accepted proof? Link this to the dependent-proof
  invalidation policy in R1.2 and R1.5.
  #followup[
    *New pipeline description — verification is not finding a satisfying run.*
    Design says to retry if the engine cannot show a “satisfiable solution”.
    Satisfiability alone does not establish a user requirement for all allowed
    executions: some satisfying state can exist while a failing state also
    exists. For example, `x = 0` is satisfiable, but is not guaranteed for an
    unconstrained input `x`.

    State acceptance in terms of Viper reporting successful verification of
    every required obligation, rather than finding a satisfying solution.
    In a standard counterexample query for assumptions `A` and goal `G`,
    unsatisfiability of `A and not G` establishes the obligation; satisfiability
    instead supplies a counterexample to it. Unknown, timeout, and backend
    errors do not establish success. This is a semantic correction to the
    pipeline criterion, not a request to describe solver internals.
  ]
  #answer[]
]
