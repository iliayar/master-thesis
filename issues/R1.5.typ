#let history(options, answer, followup) = [
  *Why are both source representations necessary for every library consumer?*
  Rechecking a library body, repairing its proof, and verifying a caller against
  its public contract are different tasks. Shipping both representations does
  not by itself establish that either describes the linked library version.
  Conversely, a shared library can be accompanied by a contract artifact.
  Which task requires each artifact, how is it tied to the actual library,
  and which changes invalidate a caller's previous verification result?
  #options[
    + Require verification sources for independently rechecking and repairing
      dependencies, with an explicit source-to-library correspondence assumption.
    + Verify consumers modularly against version-bound interface contracts,
      explicitly stating how library conformance is established or trusted.
  ]
  #answer[]
]
