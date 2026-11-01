#let history(options, answer, followup) = [
  *Which semantic differences must the Viper encoding account for?*
  Viper's mathematical integers do not automatically model bounded Cangjie
  integer operations. For example, proving that increment increases a value
  requires accounting for the source type's boundary behavior. State the
  relationship between source executions and Viper executions, including
  numeric operations, struct updates, control flow, and failures admitted by
  R1.6. Which obligations establish this relationship, and which parts remain
  trusted? Unsupported semantics should not be justified by textual similarity.
  #answer[]
]
