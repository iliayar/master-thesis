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
    *New subset revision — iteration boundary conflicts.*
    The subset list now admits classes and structs containing class references,
    with no class inheritance or interface default implementations. These are
    useful scope decisions, but the following paragraph still says classes
    arrive in the second iteration. Which list describes the first deliverable?
    Align the two passages; reference-containing structs also require aliasing
    support whenever they are admitted. Interface implementation still leaves
    dispatch through interface-typed values to be included or excluded.
    The original library-coverage and concurrency questions remain open.
  ]
  #answer[]
]
