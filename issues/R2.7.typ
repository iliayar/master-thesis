#let history(options, answer, followup) = [
  *How is a lemma applied, what may its body do, and who writes it?*
  + *Application.* A lemma with a body is a Viper method: its contract takes
    effect at a call statement, where the caller proves the precondition and
    assumes the postcondition. The agent's allowed edits (assertions, loop
    invariants, contracts) contain no call, and it may not edit executable
    code (R1.8). A proof-only lemma call is needed, removed from the compiled
    program. Axioms are now “similar to `@Lemma`”, so this also decides how
    axioms are used (moved from R2.6).
  + *Body.* The lemma is a Cangjie `func`, so its body could contain executable
    statements. Lemma calls are erased, so the body never runs: if it writes a
    field or allocates, Viper assumes an effect that does not happen at runtime.
    Restrict the body to proof steps: assertions, `if`/`match` case splits,
    local values, and calls to lemmas. Executable code must not call a lemma.
  + *Termination.* Viper does not check termination by default. It
    #link("https://viper.ethz.ch/tutorial/print.html#term_methods")[checks a
    method only when it has a `decreases` clause], so the requirement is
    FormalCangjie's, not Viper's. Besides `*`, forbid the wildcard `_`, which
    #link("https://viper.ethz.ch/tutorial/print.html#wildcard")[assumes
    termination without a check]. A bare `@Decreases` (Viper's empty tuple)
    suits only non-recursive lemmas; recursive and mutually recursive lemmas
    need a measure. Viper does not check termination of function applications
    inside methods, so specification functions used by lemmas need their own
    checked measures. (`@Descreases` in the example is presumably
    `@Decreases`.)
  + *Authority.* May the agent write lemmas, or only call them? The allowed
    agent edits in “Intermediate Cangjie dialect” do not include either.
  #options[
    + The agent may add lemmas and proof-only lemma calls; both are
      agent-owned, checked, and erased. User lemmas and axioms stay protected.
    + Lemmas are user-written (like axioms, but proved); the agent may only
      call them.
  ]
  #followup[
    The revised contract DSL lists lemmas alongside predicates. That names
    the callee but does not yet identify a proof step: what source construct
    invokes a lemma, checks its precondition, and makes its postcondition
    available to subsequent steps without changing executable behavior?
    Distinguish that construct from a predicate occurrence in an assertion
    (R2.3). The body, termination and authorship questions above remain open.
  ]
  #answer[]
]
