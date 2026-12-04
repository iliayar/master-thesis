#let history(options, answer, followup) = [
  *What is the contract language, and who writes permissions?*
  Which assertions, arithmetic, state references and quantifiers can a user
  write? Viper commands such as `inhale` are not assertions (R1.3). Machine
  and mathematical addition disagree at the type boundary. Requiring full
  permission to both `x.f` and `y.f` excludes aliases, so who supplies it?
  #options[
    + Hide permissions in user contracts; generate alias-preserving footprints
      and restrict agent annotations to the contracts it may edit.
    + Expose `acc` in the assertion language (as in `cangjie/test.cj`).
  ]
  #followup[
    *Closed.* Contracts, invariants and predicate bodies now explicitly take
    assertions. They admit Cangjie names, `result`, `old` and predicates
    (including predicate methods), not executable calls or lemma proof steps
    (R2.7). Both `forall` and `exists` bind mathematical integers; a machine
    range must be expressed as a restriction, not assumed for the binder.

    Viper arithmetic gives mathematical results and requires expressions to
    be well-defined (e.g. a nonzero divisor). There is no need to change
    assertion semantics under `@OverflowWrapping`: for a wrapping `UInt32`
    increment, `result == (x + 1) % 4294967296` describes even the maximum
    input, where `result == x + 1` is false. No special wrapping operator is
    needed. Executable overflow checks remain governed by R1.6.

    Explicit permissions selected, implicit footprints rejected. A field
    read needs available permission; a predicate can package it, not create
    it. Callers establish permission preconditions; R1.9 limits agent edits.
  ]
]
