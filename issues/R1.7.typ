#let history(options, answer, followup) = [
  *What does the second iteration commit to beyond merely accepting classes?*
  Classes alone do not establish standard-library coverage: selected APIs may
  also require other language features and verified or trusted library contracts.
  Which representative class-based programs or APIs are in scope, and is their
  support a thesis deliverable or future work? State the intended boundary for
  aliasing, inheritance/dynamic dispatch, and concurrency; these determine the
  proof obligations even before a translation strategy is chosen.
  Detailed class translation proposals can remain deferred to the notes.
  #followup[
    *Current assessment — iteration boundary still unspecified.*
    The subset admits classes and structs containing class references, with
    no class inheritance or interface default implementations. The author
    removed “classes” from “The second iteration will also include classes”,
    but left “The second iteration will also include” without a feature.
    This no longer explicitly postpones classes, but still leaves the second
    deliverable undefined. State whether classes are in the first deliverable
    and what, if anything, is deferred. This is a scope question, not a wording
    correction. Reference-containing structs require aliasing support whenever
    admitted. Interface-typed dispatch, representative library coverage, and
    concurrency remain to be bounded; translation details stay in the notes.
  ]
  #answer[]
]
