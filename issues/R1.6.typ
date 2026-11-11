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
    *Review of the rewritten subset — remains open.*
    Accepted scope choices: `Bool`, recursive top-level functions, ordinary
    struct copy/mutation semantics with class-valued fields, and a class model
    excluding class inheritance and interface default implementations.
    Class references inside copied structs can still alias; value-type
    copying must not be read as deep-copying those objects.

    + *Arithmetic must agree with the claimed source semantics.*
      The #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/basic_data_type/integer.md")[Cangjie integer reference]
      documents bounded signed and unsigned types, including `Int64` and
      `UInt64`, rather than unbounded primitive `Int`/`UInt` types. The
      #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/reflect_and_annotation/anno.md")[overflow policy]
      defaults to throwing, with wrapping and saturating alternatives.
      Specify which source types the proposed names denote. Mathematical
      integers in the proof language are fine, but silently dropping source
      overflow is not semantics preservation: incrementing a maximal source
      value may throw rather than produce the mathematical successor.
      #options[
        + Use mathematical integers internally and prove source-range
          obligations for operations and conversions; reject unsupported
          overflow policies. This keeps the intended executable guarantee.
        + Model the supported source overflow behavior explicitly.
        + Make no-overflow an explicit trusted premise, or limit the claim to
          a mathematical-integer dialect rather than ordinary Cangjie execution.
          Either choice must also narrow the guarantee in the Overview.
      ]
      Unbounded unsigned numbers still need a rule for subtraction below zero.
      Translation details stay in R1.12; the runtime-claim conflict is in R1.4.
    + *The executable subset is still incomplete.* The old control-flow bullet
      is gone. State which basic statements and operators are admitted, whether
      constructors and instance methods are included despite listing only
      top-level functions, and whether exception constructs are supported.
      A short whitelist with rejection of unlisted constructs is sufficient;
      a complete language grammar is not requested. Termination and runtime-error
      guarantees remain in R1.10; recursion alone does not choose either.
    + *Manual proof versus unsupported semantics.* A user can supply an
      invariant when automatic proof search fails for supported code. If the
      source construct itself has no translation, a manual FormalCangjie proof
      does not establish anything about it without a semantics-preserving
      encoding or an explicit trusted correspondence assumption. Distinguish
      these cases. Using a trusted package interface instead is conditional
      verification of its consumers, not a checked proof of that package.
      The authority and guarantee of user-supplied axioms are tracked in R1.3;
      call-site obligations remain in R1.9.

    The conflict between classes in this list and “second iteration” below is
    tracked in R1.7. No class-translation proposal is requested at this step.
  ]
  #answer[]
]
