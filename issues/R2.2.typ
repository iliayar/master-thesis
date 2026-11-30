#let history(options, answer, followup) = [
  *A weaker proof language does not prevent contradictions.*
  The section says the goal is “the less powerful proof language that will
  not allow to derive contradiction”. Proof power and soundness are separate:
  - A contradiction enters through *assumptions*: inconsistent axioms,
    user-trusted package contracts, a nonterminating recursive specification
    function, or an unsound encoding. A checked step cannot derive `false`
    from consistent assumptions, however strong the step is: a Dafny lemma is
    as safe as an `assert`, because its body is verified.
  - The listed constructs do not exclude vacuity either: an agent `requires`
    on a non-public function can be unsatisfiable. R1.9 accepted this because
    every caller must establish it.
  So the guarantee is the one already accepted in R1.3: every agent construct
  is checked and none adds an assumption. Restricting the constructs only
  limits what can be proved; for example, without checked recursive
  definitions and lemmas, properties that need induction over a recursive
  definition are not provable. This also differs from the target you gave
  for the proof-constructs research (general proofs in the chosen logic).

  The sidenote's “guardrails to check for unsoundness presence” cannot be
  complete: consistency of assumptions is undecidable in general. Trying to
  prove `false` at chosen points (a smoke check) can report some
  contradictions in user axioms or vacuous preconditions; failing to prove
  `false` does not show consistency.

  What is the soundness argument, and how much proof power is intended?
  #options[
    + Keep contracts, assertions, and loop/class invariants; base soundness on
      “checked, no added assumptions” (R1.3) and state the expressiveness
      limit explicitly.
    + Add checked pure functions, lemmas, and limited ghost state, with
      checked termination for them
      (#link("http://thesis.pc.l/research-proof-constructs.html")[proof
      constructs research]); the soundness argument is unchanged.
  ]
  In both cases, a smoke check can be a diagnostic for user-introduced
  assumptions, not a soundness guarantee.
  #followup[
    *Closed.*
    The section now says FormalCangjie is “less permissive” than Viper rather
    than “less powerful”. Read with R1.3, this is the correct argument: the
    agent gets no assumption-producing operations (`inhale`, `assume`, axioms,
    unchecked termination), so every agent construct is checked. Proof power
    is added separately through checked lemmas (R2.7), which does not affect
    this argument. An unsatisfiable agent precondition on a non-public function
    is not a counterexample: callers must establish it (R1.9).

    The sidenote's guardrails for user-introduced contradictions are accepted
    as diagnostics, e.g. trying to prove `false` at chosen points; failing to
    prove `false` does not establish consistency. (“Ciper” is presumably
    “Viper”.)
  ]
]
