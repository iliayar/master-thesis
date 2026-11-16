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
  #answer[ The "second iteration" is dropped, the scope of it will be decided when first one is implemented and tested ]
  #followup[
    *Closed at scope-definition level.*
    The answer drops a committed second iteration, and the revised paragraph
    makes subsequent features optional, to be selected only after the first
    implementation is tested. Classes and reference-containing structs remain
    in the explicitly listed current subset. The former second-iteration
    conflict and its incomplete replacement sentence are resolved.

    The prose also removes the implication that adding classes establishes
    broad standard-library coverage. The accepted deliverable is the listed
    subset, not unspecified library support or a promised future feature set.
    This does not add concurrency to that subset. Unsupported packages remain
    subject to the explicit user-authorized trust policy accepted in R1.6.

    Closing this scope issue does not waive preservation of aliasing or the
    ordinary dispatch semantics of admitted interface operations; those are
    translation obligations in R1.11/R1.12, not reasons to demand a second
    iteration now. Representative evaluation programs and evidence of cheaper
    maintenance belong to the deferred Evaluation work in R1.1. Detailed class
    translation remains in the existing notes, subject to the review workflow.
  ]
]
