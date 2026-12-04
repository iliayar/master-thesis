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
    *Reopened after the overflow-policy revision.*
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
      + Mathematical integers with mandatory range proofs: previously rejected
        by the author as too strong; now reconsidered for throwing operations.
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

    *Remaining question:* does “arithmetic operations will require evidence
    of overflow absence” apply to wrapping operations too? Wrapping overflow
    is defined behavior, not a runtime failure.
    #options[
      + Prove overflow absence where it would throw; allow and encode wrapping
        results exactly. Recommended. Division by zero still needs a proof.
      + Prove absence under both policies: sound, but rejects intentional
        wraparound. State this stronger restriction explicitly.
    ]
    Wrapping `x + 1` at `Int64.Max` distinguishes these choices. Please clarify
    the original text. Neither choice needs exception handlers; failed safety
    obligations must fail verification. R1.9 still forbids agent-added public
    preconditions, so new public input bounds require the user.

    Only throwing and wrapping are named in the revised subset. Saturating
    arithmetic is therefore still outside it under the existing unsupported-
    package rule; support for all Cangjie overflow policies is not implied.
  ]
  #answer[]
]
