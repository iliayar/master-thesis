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
    *Closed at subset-scope level.*
    Accepted: signed and unsigned 32/64-bit integers, `Bool`, recursive
    top-level functions, struct copy/mutation with class-valued fields,
    classes without class inheritance or interface default implementations,
    immutable enums, `if`, `let`/`var`, `while`, `for`, `match`, and
    constructors/methods lowered to functions with an initialization construct.
    Copying a struct does not copy the objects it refers to.

    Arithmetic: wrapping with mandatory `@OverflowWrapping`, per the
    #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/reflect_and_annotation/anno.md")[Cangjie overflow policy].
    #options[
      + Mathematical integers with mandatory range proofs: rejected by the
        author as too strong.
      + Explicit source overflow behavior: selected (wrapping).
      + A trusted no-overflow premise or a mathematical-integer-only dialect:
        not selected.
    ]

    Exceptions and `throw`/`try`/`catch` are excluded. This does not make
    admitted operations failure-free (division by zero; R1.10).

    Unsupported packages: the user must explicitly opt the package out; its
    contracts become user-defined axioms (R1.3). The removed manual-proof
    fallback was insufficient: proving a hand-written model does not connect
    it to unsupported source semantics.
  ]
]
