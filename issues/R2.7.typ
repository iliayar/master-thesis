#let history(options, answer, followup) = [
  *How is a lemma applied, what may its body do, and who writes it?*
  + *Application:* which erased proof step checks a lemma's precondition and
    makes its postcondition available? This also governs axiom calls (R2.6).
    Lemmas are not assertion terms (R2.3); R1.8's agent edit list currently
    includes neither lemma declarations nor calls.
  + *Body:* what proof steps are allowed (assertions, case splits, locals,
    other lemma calls)? An erased write or allocation would prove a heap
    change absent at runtime. Executable behavior must not depend on a lemma.
  + *Termination:* FormalCangjie must require the check;
    #link("https://viper.ethz.ch/tutorial/print.html#term_methods")[Viper requires a decreases clause].
    The text forbids `*` and #link("https://viper.ethz.ch/tutorial/print.html#wildcard")[`_`];
    a bare `@Decreases` gives no decreasing measure for recursion. How are
    recursive cycles checked, including mutual recursion? Specification
    functions called from methods need their own termination checks.
  #options[
    + The agent may add lemmas and proof-only lemma calls; both are
      agent-owned, checked, and erased. User lemmas and axioms stay protected.
    + Lemmas are user-written (like axioms, but proved); the agent may only
      call them.
  ]
  #followup[
    Excluding calls from assertions settles where lemmas cannot be used,
    not how they are invoked, checked or authorized.
  ]
  #answer[]
]
