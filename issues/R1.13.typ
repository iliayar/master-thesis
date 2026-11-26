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
    *Current assessment.*
    The pipeline still retries when the engine “can't show the satisfiable
    solution”. A satisfying state does not prove a requirement for all
    executions: `x = 0` is satisfiable but not guaranteed for unconstrained
    `x`. A Viper obligation with assumptions `A` and goal `G` holds when
    `A and not G` is unsatisfiable; a satisfying model is a counterexample.
    Acceptance should mean Viper reports success for every required obligation
    of the current program; unknown, timeout, and backend errors are not
    success. If repair cannot reach that, the run is not verified.

    Not asked here: which dependent proofs to recheck after a change (R1.2),
    retry limits, or annotation-retention algorithms. Reusing annotation text
    is not reusing a verification result; an old success cannot replace a
    required current check.
  ]
  #answer[]
]
