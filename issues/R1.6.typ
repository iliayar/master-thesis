#let history(options, answer, followup) = [
  *What exactly is admitted by the first subset?*
  “Primitives”, “structs”, and “etc.” do not define a semantic boundary.
  Decide which numeric types and overflow behavior, struct copy/mutation
  behavior, recursion, and abnormal exits are included. State whether structs
  may contain references, and whether calls to code outside the subset are
  rejected or depend on explicit trusted specifications. Unsupported constructs
  must not silently become unconstrained or assumed-correct operations.
  A small explicit subset with rejection outside it is sufficient; full
  language support is not required.
  #followup[
    *Closed after clarification of the executable overflow policy.*
    Accepted: signed and unsigned 32/64-bit integers, `Bool`, recursive
    top-level functions, struct copy/mutation with class-valued fields,
    classes without class inheritance or interface default implementations,
    immutable enums, `if`, `let`/`var`, `while`, `for`, `match`, and
    constructors/methods lowered to functions with an initialization construct.
    Copying a struct does not copy the objects it refers to.

    Previously accepted: wrapping with mandatory `@OverflowWrapping`, per the
    #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/reflect_and_annotation/anno.md")[Cangjie overflow policy].
    The revised source now admits default throwing and explicit wrapping.
    This supersedes the wrapping-only choice, not the exclusion of exception
    constructs. Proving failures unreachable is compatible with R1.10.
    #options[
      + Mandatory range proofs for all policies: rejected as too strong.
        The clarified subset requires overflow absence for default throwing only.
      + Explicit source overflow behavior: previously selected as wrapping only;
        the revised text admits throwing as well.
      + A trusted no-overflow premise or a mathematical-integer-only dialect:
        not selected.
    ]

    Exceptions and `throw`/`try`/`catch` are excluded. This does not make
    admitted operations failure-free (division by zero; R1.10).

    Unsupported packages: the user must explicitly opt the package out; its
    contracts become user-defined axioms (R1.3). The removed manual-proof
    fallback was insufficient: proving a hand-written model does not connect
    it to unsupported source semantics.

    The issue was reopened because “arithmetic operations will require evidence
    of overflow absence” appeared to include wrapping operations. The revised
    sentence limits that obligation to functions with default behaviour.
    #options[
      + Selected: prove overflow absent under default throwing; permit
        wraparound under `@OverflowWrapping`. At `Int64.Max`, wrapping `x + 1`
        yields `Int64.Min`, while the default operation cannot pass its safety
        check on that input.
      + Not selected: require absence under both policies, rejecting
        intentional wraparound.
    ]
    Division by zero still requires a safety proof under either policy (R1.10).
    Failed obligations must fail verification. R1.9 still forbids agent-added
    public preconditions, so new public input bounds require the user.

    Only throwing and wrapping are named in the revised subset. Saturating
    arithmetic is therefore still outside it under the existing unsupported-
    package rule; support for all Cangjie overflow policies is not implied.
  ]
]
