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
    *Partially resolved — safety and termination policies now stated.*
    The revised subset requires correctness proofs for admitted operations that
    may fail, with a nonzero denominator as the division example. This selects
    prevention of division-by-zero failures, not exclusion or permission to fail.
    With the protection of translator obligations, this is sufficient at the design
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

    *Termination clarification resolved.*
    The main text now explicitly says that function termination is not checked,
    agreeing with the author's answer. No particular “normal return” wording is
    required. As the #link("https://viper.ethz.ch/tutorial/")[Viper tutorial]
    explains, partial correctness constrains states reached by execution.
    For a diverging execution there is no final return state: the contract's
    return implication is vacuously satisfied, rather than its postcondition
    being evaluated and found true in a nonexistent final state. For example,
    a safely diverging method may satisfy `ensures false` without making
    the proposition `false` true. This is consistent with, not an objection to,
    saying that postconditions hold if the function returns normally.
    The chosen executable-code policy does not authorize ill-defined recursive
    functions in the specification logic.

    The earlier exhaustive “only possible runtime error” claim is removed.
    Its resource-exhaustion objection is no longer a demand to qualify that
    deleted claim. The detailed model boundary belongs with the translation
    semantics, not a requirement to verify the runtime or OS here.

    *Remaining concern — the causal claim about exception exclusion.*
    “Most of the runtime errors from complete Cangjie are impossible due to
    lack of exceptions” is still not justified by excluding exception syntax.
    An exception is a mechanism for reporting a failure, not necessarily its
    cause. Errors can be eliminated by excluding their originating operations
    or proving those operations safe; omitting `throw`/`try` alone does neither.
    The new safety-proof requirement is the correct policy. Remove the
    unsupported causal claim or attribute eliminated failures to specific
    subset restrictions, without needing a claim about “most” of all errors.

    The nonzero-divisor obligation also applies to integer remainder (`%`) if
    admitted; detailed operator coverage and encoding remain in R1.12.
    Existing high-level contracts and user-authorized trust decisions settle
    the user-responsibility question here. The sole remaining current-section
    concern is the causal assertion, not the accepted partial-correctness or
    division-safety choices.
  ]
  #answer[]
]
