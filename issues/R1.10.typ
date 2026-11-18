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
    *Partially resolved — division safety policy now specified.*
    The revised subset requires a proof of a nonzero denominator for every
    division operation. This selects prevention of division-by-zero failures,
    not exclusion of division or permission for it to fail. Together with the
    protection of translator obligations, this is sufficient at the design
    level; it does not require implementing exception handlers. Guards or
    contracts may discharge the obligation, subject to the existing prohibition
    on agent changes to public and user-owned contracts.

    This resolves the earlier factual objection to “no implicit runtime errors”:
    #link("https://docs.cangjie-lang.cn/en/docs/1.0.0/print.html")[
      the Cangjie 1.0.0 manual's `safeDiv` example
    ] checks an `Int64` divisor to avoid an arithmetic exception without any
    explicit `throw` at the division site. The
    #link("https://docs.cangjie-lang.cn/en/docs/0.53.13/user_manual/source_en/reflect_and_annotation/anno.html")[
      overflow annotation documentation
    ] addresses out-of-range results, not a valid result for division by zero.
    The new proof obligation handles that distinction.

    The alternatives previously offered were:
    #options[
      + Prove failing operations safe under the preconditions — now selected
        for division through the required nonzero-denominator proof.
      + Exclude potentially failing operations such as division from the subset.
      + Allow runtime failures and promise only normal-return correctness,
        preserving failing exits rather than fabricating ordinary results.
    ]
    The latter two alternatives were not selected for division.

    *Remaining source clarifications:*
    + The author has chosen not to check executable termination. State in the
      main guarantee that postconditions hold on normal return and that return
      is not guaranteed; this still appears only in the answer. This does not
      permit ill-defined recursive functions in the specification logic.
    + Qualify “the only possible runtime error” by the verification model's
      boundary. Recursive calls and allocation do not establish freedom from
      resource exhaustion on a finite runtime. Explicitly excluding stack/memory
      exhaustion would make this a modeled-error claim, not a claim about every
      physical execution. No verification of the runtime or OS is requested.

    The nonzero-divisor obligation should also cover integer remainder (`%`)
    if admitted: the same Cangjie manual defines it using integer division.
    The detailed operator coverage and encoding remain in R1.12, not a request
    to implement or enumerate every translation rule here.
    Existing high-level contracts and user-authorized trust decisions already
    settle the original user-responsibility question at this level; no demand
    to handwrite all proof annotations is being added.
  ]
  #answer[]
]
