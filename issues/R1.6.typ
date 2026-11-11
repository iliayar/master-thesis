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
    *Updated subset assessment — types and member functions resolved.*
    Accepted: signed and unsigned 64-bit and 32-bit integers, `Bool`, recursive
    top-level functions, ordinary struct copy/mutation semantics with
    class-valued fields, classes without class inheritance or interface default
    implementations, and immutable enums. The list includes `if`, `let`/`var`,
    `while`, `for`, and `match`. Constructors and methods are now explicitly
    admitted, with semantics-preserving lowering to functions and an additional
    initialization construct. Its encoding belongs to R1.11/R1.12, not this
    subset overview. Class references inside copied structs can still alias;
    value-type copying is not a deep copy of objects.

    *Arithmetic decision.* The author chose wrapping semantics with mandatory
    source `@OverflowWrapping` annotations. The prose now agrees. The
    #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/reflect_and_annotation/anno.md")[Cangjie overflow policy]
    supports wrapping; the previous unbounded-arithmetic mismatch is resolved
    at overview level in R1.4. The earlier alternatives remain recorded:
    #options[
      + Mathematical integers with mandatory source-range proofs: not selected;
        the author rejected requiring overflow freedom as too strong.
      + Explicit source overflow behavior: selected, specifically wrapping
        under mandatory `@OverflowWrapping`.
      + A trusted no-overflow premise or a mathematical-integer-only dialect:
        considered but not selected.
    ]

    *Resolved numeric boundary.* The
    #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/basic_data_type/integer.md")[source integer types]
    are now identified as `Int64`/`UInt64` and their 32-bit counterparts.
    This fixes the widths needed for wrapping. Faithful operation/conversion
    encoding remains in R1.12; exceptional cases such as division by zero
    remain in R1.10. Wrapping alone does not promise runtime-error freedom.

    Remaining questions:
    + *Exception constructs.* Are source `throw`, `try`, and `catch` supported,
      or excluded from this subset? This is distinct from a supported arithmetic
      operation failing at runtime. An explicit exclusion is sufficient;
      exception-handling implementation is not being requested. R1.10 still
      tracks what verification promises about termination and exceptional exits.
    + *Manual proof versus unsupported semantics.* The trusted-package route
      now uses explicit user authorization to skip verification of contracts,
      consistent in intent with the experimental policy accepted in R1.3.
      The alternative still says a user can manually prove a package containing
      unsupported constructs in FormalCangjie. Distinguish missing proof
      annotations for supported code from a missing source translation:
      a proof of a hand-written model is not a proof of the source unless
      their correspondence is established or explicitly trusted.

    The meaning of “skip verification” at calls is now made explicit as an
    outstanding question in R1.9. Trusting a package implementation does not
    remove its callers' contract obligations.

    The iteration/library scope remains in R1.7. No class-translation proposal
    is requested at this step.
  ]
  #answer[]
]
