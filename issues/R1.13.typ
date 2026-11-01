#let history(options, answer, followup) = [
  *What is the acceptance condition for a complete verification run?*
  Define which bodies, contracts, and generated obligations must succeed, and
  how success is associated with the current source, dependencies, and
  specifications. A timeout, backend error, unchecked body, or stale result
  cannot establish a new verification success. Under what conditions may an
  earlier result be reused after an edit, and what happens when LLM repair
  cannot produce an accepted proof? Link this to the dependent-proof
  invalidation policy in R1.2 and R1.5.
  #answer[]
]
