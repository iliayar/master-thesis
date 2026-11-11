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
    *Closed at subset-scope level after the exception and trust revisions.*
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

    *Resolved exception boundary.* The source now explicitly excludes
    exceptions and their associated constructs, including `throw`, `try`, and
    `catch`. This resolves the syntactic subset question. It does not establish
    that otherwise supported operations cannot fail, for example through
    division by zero. The guarantee for such failures and for termination
    remains in R1.10, with faithful encoding in R1.12.

    *Resolved unsupported-package policy.* The manual-proof fallback has been
    removed. A package containing unsupported constructs must now be explicitly
    opted out by the user; its contracts become user-defined axioms. This agrees
    with the experimental trust policy accepted in R1.3. The package is trusted,
    not verified, and dependent proofs are conditional on those contracts.
    It is not an automatic or agent-selected bypass.

    The removed manual-proof route was insufficient because a proof of a
    hand-written model does not establish correspondence with unsupported
    source semantics. Supplying proof annotations for supported code remains
    distinct from providing a missing translation.

    Trusted-package caller obligations and generated-contract safety remain
    in R1.9; trust does not waive precondition or permission checks. Iteration
    and library scope remain in R1.7, and source/encoding preservation remains
    in R1.11/R1.12. Closing the subset issue does not discharge these separate
    obligations or require a class-translation proposal at this step.
  ]
]
