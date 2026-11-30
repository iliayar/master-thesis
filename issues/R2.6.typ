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
    *Partially resolved — only the use of an axiom remains.*
    Settled by marking `@Axiom` as user-owned: only users write or change
    axioms, and an agent-added or agent-edited `@Axiom` is rejected through
    the ownership attribute (R1.3, R2.1). Allowing them in verified packages
    as well as opted-out ones follows from the text; results are conditional
    on them, as R1.3 already accepts. As an ordinary function declaration, an
    axiom may take parameters.

    Remaining: how a proof uses the axiom. Its contract takes effect only at a
    call, and the agent may not add calls to executable code (R1.8). Options:
    the two above (a proof-only call removed from the compiled program, or a
    global fact with no call), or a third that needs no new edit kind:
    + An axiom is an abstract (bodyless) Viper function returning `Bool`. A
      proof uses it by mentioning it in an assertion the agent may already
      add, `@Assert(user_axiom(x))`. Viper
      #link("https://viper.ethz.ch/tutorial/functions.html")[checks the
      function precondition at every application and then assumes its
      postcondition]. This requires the contract language to allow function
      applications (R2.3).
    One sentence in the axiom item is enough.
  ]
  #answer[]
]
