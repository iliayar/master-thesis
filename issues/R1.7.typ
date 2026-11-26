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
    *Iteration boundary still unspecified.*
    “The second iteration will also include” now names no feature, so the
    second deliverable is undefined. State whether classes are in the first
    deliverable and what, if anything, is deferred. Interface dispatch,
    library coverage, and concurrency remain unbounded.
  ]
  #answer[ The "second iteration" is dropped, the scope of it will be decided when first one is implemented and tested ]
  #followup[
    *Closed.*
    The committed second iteration is dropped; further features are optional
    and chosen after the first implementation is tested. The listed subset,
    including classes and reference-containing structs, is the deliverable.
    No broad standard-library coverage or concurrency is claimed. Aliasing and
    interface dispatch remain translation obligations (R1.11/R1.12);
    evaluation programs belong to R1.1.
  ]
]
