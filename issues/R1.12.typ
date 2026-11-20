#let history(options, answer, followup) = [
  *Which semantic differences must the Viper encoding account for?*
  Viper's mathematical integers do not automatically model bounded Cangjie
  integer operations. For example, proving that increment increases a value
  requires accounting for the source type's boundary behavior. State the
  relationship between source executions and Viper executions, including
  numeric operations, struct updates, control flow, and failures admitted by
  R1.6. Which obligations establish this relationship, and which parts remain
  trusted? Unsupported semantics should not be justified by textual similarity.
  #followup[
    *Duplicate requirements removed; concrete encoding rules remain open.*
    The Overview already makes both translations trusted and excludes formal
    proofs of their correctness. R1.4/R1.6 settle integer widths and wrapping;
    R1.10 settles operation-safety checks and the absence of termination checks.
    These decisions do not need another answer here.

    The remaining question is how those choices are represented in Viper.
    For example, ordinary addition on Viper integers does not wrap at the
    Cangjie type's boundary. “Almost as is” does not yet describe that encoding.
    When designing the translation rules, show how supported operations,
    struct copying, references, and control flow implement the chosen semantics.
    This asks for concrete rules and their explanation, not a formal proof of
    the translator or a new decision about its trusted status.
    Contract protection stays settled in R1.8/R1.9; whole-run acceptance is R1.13.
  ]
  #answer[]
]
