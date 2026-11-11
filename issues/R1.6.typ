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
    *Updated subset assessment — wrapping accepted; remaining scope questions.*
    Accepted: `Bool`, recursive top-level functions, ordinary struct
    copy/mutation semantics with class-valued fields, classes without class
    inheritance or interface default implementations, and the newly listed
    immutable enums. The revised list also explicitly includes `if`,
    `let`/`var`, `while`, `for`, and `match`. Class references inside copied
    structs can still alias; value-type copying is not a deep copy of objects.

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

    Remaining questions:
    + *Concrete integer types and widths.* The
      #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/basic_data_type/integer.md")[Cangjie integer reference]
      lists types such as `Int64` and `UInt64`. What do `Int` and `UInt` denote
      here? Wrapping depends on the width: unsigned addition wraps modulo
      `2^w`, and signed results must be interpreted in the corresponding signed
      range. Selecting concrete types is sufficient; no implementation is
      requested. Operation/conversion encoding and exceptional cases such as
      division by zero remain in R1.12/R1.10. Wrapping alone is not a claim of
      runtime-error freedom.
    + *Remaining executable boundary.* The new control-flow list resolves its
      earlier omission. Clarify whether constructors and instance methods are
      included despite listing only top-level functions, and whether exception
      constructs are admitted. A short whitelist with rejection outside it is
      sufficient; a complete grammar is not required. Termination and error
      guarantees remain in R1.10.
    + *Manual proof versus unsupported semantics.* The experimental user-axiom
      path is now explicitly a trusted contract for an unverified package,
      accepted in R1.3. The other path still says a user can manually prove a
      package containing unsupported constructs in FormalCangjie. Distinguish
      failure of automatic proof search for supported code from absence of a
      source translation: the latter requires a semantics-preserving encoding
      or an explicit trusted correspondence, not merely a hand-written proof.
      Call-site obligations remain in R1.9.

    The iteration/library scope remains in R1.7. No class-translation proposal
    is requested at this step.
  ]
  #answer[]
]
