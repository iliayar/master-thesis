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
    *Current scope — acceptance of a verification run.*
    Contract ownership and permitted agent edits are settled in R1.8/R1.9.
    R1.9 already accepts checking bodies against their contracts and checking
    preconditions and permissions at calls. R1.8/R1.11 already accept regeneration
    and reproving after source changes. These are not new questions here.

    One current error remains: the pipeline retries if the engine cannot show
    a “satisfiable solution”. Finding one satisfying state does not prove a
    requirement for all allowed executions. For example, `x = 0` is satisfiable,
    but is not guaranteed for an unconstrained input `x`.
    Acceptance should mean that Viper reports successful verification of every
    required obligation for the current checked program and its contracts.
    Explicitly user-trusted packages remain assumptions, not checked bodies.
    In a standard counterexample query with assumptions `A` and goal `G`,
    unsatisfiability of `A and not G` proves the obligation; satisfiability
    instead gives a counterexample. Unknown, timeout, and backend errors do not
    establish success.

    Contract compatibility and which dependent proofs need checking after a
    change belong to the deferred R1.2, not a second policy requested here.
    R1.5 has already settled library trust; the original reference to it is
    not an additional open invalidation question.
    R1.13 only needs the acceptance rule to respect the result of that policy:
    an old success cannot stand in for a required current check.
    Reusing annotation text as a candidate is different from reusing a successful
    verification result; no annotation-retention algorithm is requested.

    If repair does not establish the required proofs, the run is not verified.
    This does not require a particular retry limit or recovery interface.
    Reporting repair costs and failures for the experiment belongs to R1.1.
  ]
  #answer[]
]
