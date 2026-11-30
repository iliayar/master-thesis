#let history(options, answer, followup) = [
  *How is a user axiom used, and who may write one?*
  `@Axiom` marks an empty function whose contract is assumed rather than
  proved. Several parts of its meaning are not yet stated:
  + *Use.* A contract on a Viper method is used only at a call: the caller
    proves the precondition and then assumes the postcondition. Who inserts
    `user_axiom()`? The agent may not change executable code (R1.8), and its
    allowed edits (assertions, loop invariants, contracts) contain no call.
    Without a call, the axiom has to be a global fact, such as a Viper domain
    axiom, and then its precondition has no call site to be checked at.
  + *Parameters.* Without parameters, the contract can mention only global
    state. A fact about values, such as a property of every list, needs
    parameters (each call instantiates it) or a quantifier.
  + *Executable code.* `func user_axiom() {}` is an ordinary Cangjie function;
    a call to it in source runs at runtime. A proof-only use must be erased
    from the executable program.
  + *Authority.* Only users may write or change `@Axiom` (R1.3). With
    ownership as an attribute (R2.1), an agent-added `@Axiom` or an agent edit
    of a user one must be rejected through that attribute.
  + *Scope.* R1.3 accepted user axioms as the contracts of explicitly
    opted-out packages. `@Axiom` also allows user assumptions inside verified
    packages. This is consistent with R1.3's authority rule: results are
    conditional on these assumptions. State that it is intended.
  #options[
    + A proof-only, possibly parameterized declaration, used through a
      proof-only call that the agent may add; erased from executable code;
      translated to a bodyless Viper method. Opted-out package functions
      already behave like this at executable call sites.
    + A global fact: `@Axiom` with one closed (quantified) statement and no
      precondition, translated to a Viper domain axiom; no call needed.
  ]
  #followup[
    *Closed; the remaining question moved to R2.7.*
    Settled by the revised text: only users write or change `@Axiom`; an
    agent-added or agent-edited axiom is rejected through the ownership
    attribute (R1.3, R2.1). Allowing axioms in verified packages as well as
    opted-out ones follows from the text; results are conditional on them,
    as R1.3 already accepts. Axioms may take parameters.

    Axioms are now “similar to `@Lemma`”, so an axiom is used the way a lemma
    is: at a call. The earlier alternatives (a global fact with no call, or
    an abstract Boolean function mentioned in `@Assert`) were not selected.
    How a lemma or axiom call is made without editing executable code is
    tracked in R2.7.
  ]
]
