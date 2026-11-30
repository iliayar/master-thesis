#let history(options, answer, followup) = [
  *Annotations do not pass through Cangjie's semantic checks.*
  The translation section says code “gets through semantic checks and get
  annotated with types, FormalCangjie annotations are preserved”. Cangjie
  #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/Macro/implementation_of_macros.md")[expands
  macros on the syntax tree first]; type checking follows on the expanded
  code. In the prototype (`cangjie/test.cj.macrocall`), `@Assert` and the loop
  `@Invariant` expand to nothing, and `@Requires`/`@Ensures` return the
  declaration unchanged. The contract text survives only as printed tokens.
  Consequences:
  + Contract expressions are neither name-resolved nor type-checked by the
    compiler (`this.f`, `x.f`, the type of `x`).
  + `@Invariant(x.f < 10)` is a separate macro call. Its link to the following
    `while` is only its position, and the call leaves no node in the AST.
  + Desugaring may move or rewrite the annotated code (see R2.5 for `for`).

  How do annotations get types and stay attached to their declaration or loop
  through semantic checking and desugaring?
  #options[
    + Expand annotations into Cangjie code the compiler checks: e.g. `@Assert(e)`
      becomes a call to a stub `__assert(e)`, and contract-only primitives
      (`old`, `result`, `forall`) are declared stubs. The exporter finds the
      stubs in the typed AST and removes them. This works only for syntax that
      is valid Cangjie, and execution must be unchanged: stubs must not run.
    + Keep annotations out of the compiler: record their tokens and source
      positions during expansion, then resolve and type-check them with our
      own checker using the compiler's type information. Needs a reliable
      mapping from source position to typed AST node.
  ]
  For loops, either option can make attachment explicit by passing the loop as
  macro input, `@Invariant[e](while (...) { ... })`: parenthesized macro
  input may be any tokens.
  #answer[#text("So what, we have to make it pass in implementation, that's not problem. I don't think it should be in this spec\n")]
  #followup[
    *Closed — mechanism left to the implementation.*
    Agreed. Read as a requirement, the text already says what the design
    needs: after translation, every annotation is name-resolved and typed
    against the checked program and stays attached to its declaration or
    loop. Meeting this is part of the trusted Cangjie-to-FormalCangjie
    translation (R1.4, R1.11). The current macro prototype does not yet meet
    it, and that is an implementation task, not a design gap.

    Not selected, recorded as implementation options: stub expansion checked
    by the compiler, a separate checker over recorded tokens, and passing the
    loop as macro input to make attachment explicit.
  ]
]
