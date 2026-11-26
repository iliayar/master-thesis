#let history(options, answer, followup) = [
  *What does “verified” promise besides a postcondition on normal return?*
  Choose whether the claim includes termination, runtime-error freedom, and
  exceptional exits. Partial correctness alone can admit a diverging function
  without establishing that it ever returns a result. Also, separation of proof
  text does not remove the need for someone to specify intended behavior:
  what must a verification-unfamiliar user supply and approve, and what remains
  an explicitly trusted assumption rather than a checked property?
  #answer[ The exceptions are out of scope currently, what is runtime error then? We have no implicit runtime errors currently. No, termination is not checked ]
  #followup[
    *Closed.*
    Admitted operations that may fail need safety proofs, e.g. a nonzero
    divisor (also for `%`). Exception handlers are not required.
    #options[
      + Prove failing operations safe under the preconditions — selected.
      + Exclude potentially failing operations such as division.
      + Allow runtime failures and promise only normal-return correctness.
    ]
    The answer's “no implicit runtime errors” was factually wrong and is no
    longer in the text: the
    #link("https://docs.cangjie-lang.cn/en/docs/1.0.0/print.html")[Cangjie
    1.0.0 manual's `safeDiv` example] guards an `Int64` divisor to avoid an
    arithmetic exception with no `throw` at the division site, and
    `@OverflowWrapping` does not define division by zero. The revised text
    now says such errors remain possible and must be proved absent.

    Executable termination is not checked: the claim is partial correctness.
    A diverging execution has no final state, so its postcondition imposes
    nothing. This does not permit nonterminating recursive definitions in the
    specification logic, which could prove `false`.
  ]
]
