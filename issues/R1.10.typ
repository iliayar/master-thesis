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
    *Partially resolved — executable termination is not checked.*
    This is a valid partial-correctness scope: user postconditions hold on
    normal return, not a promise that execution eventually returns. State this
    qualification in the main guarantee; it currently appears only in the
    answer. This decision concerns executable code, not permission to introduce
    ill-defined recursive functions into the specification logic.

    *Exception syntax and implicit failures are different.*
    Excluding `throw`, `try`, and other exception constructs does not prevent
    ordinary admitted operations from throwing. Integer division by zero is
    a concrete example within the currently stated arithmetic scope:
    #link("https://docs.cangjie-lang.cn/en/docs/1.0.0/print.html")[
      the Cangjie 1.0.0 manual's `safeDiv` example
    ] tests whether an `Int64` divisor is zero specifically to avoid an
    arithmetic exception. No explicit `throw` is needed at the division site.
    #link("https://docs.cangjie-lang.cn/en/docs/0.53.13/user_manual/source_en/reflect_and_annotation/anno.html")[
      The overflow annotation documentation
    ] defines wrapping for out-of-range integer results; it does not make
    division by zero a valid wrapping operation. Thus the claim that the
    current subset has no implicit runtime errors is not established by
    excluding exception constructs or selecting wrapping overflow.

    What should verification promise about these failing operations?
    #options[
      + *Recommended:* prove they cannot fail under the function's preconditions.
        For division, generate a protected obligation that the divisor is
        nonzero. Source guards or existing contracts may discharge it; the
        agent cannot weaken a public or user-owned contract to evade the check.
        This needs no support for exception handlers.
      + Explicitly exclude potentially failing operations such as division
        from the supported subset, rather than excluding only exception syntax.
      + Promise normal-return correctness only, allowing runtime failure.
        Then the translation must preserve failing exits and the document must
        explicitly disclaim runtime-error freedom; failure cannot be translated
        into a fabricated ordinary result. This is weaker than the first option.
    ]
    These are alternatives, not an author-selected safety policy. A normal-return
    postcondition alone does not rule out a failure that bypasses normal return.
    The existing high-level user contracts and user-authorized trust decisions
    already address the original user-responsibility question at this level;
    no demand to handwrite all proof annotations is being added.
  ]
  #answer[]
]
