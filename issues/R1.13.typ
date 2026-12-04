#let history(options, answer, followup) = [
  *What is the acceptance condition for a complete verification run?*
  Which checked bodies, contracts and generated obligations must pass for
  the current source, dependencies and specifications? When may results be
  reused (R1.2/R1.5), and what if LLM repair fails?
  #followup[
    “Satisfiable solution” is not validity: `x = 0` is satisfiable but need
    not hold for arbitrary `x`. The obligation with assumptions `A` and goal
    `G` holds when `A and not G` is unsatisfiable. Require Viper success for
    every required current check. Unknown, timeout, backend error, a skipped
    required body or stale success cannot verify the run; neither can failed
    repair. Reusing annotations is not reusing a result. Dependent rechecks
    belong to R1.2; retry limits and annotation retention are not at issue.
  ]
  #answer[]
]
