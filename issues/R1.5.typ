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
  #answer[
    We will assume the contracts stated in library are already proved and treat these as axioms.
  ]
  #followup[
    *Partially resolved — trusted library contracts accepted.*
    The answer and revised Overview agree: library contracts are assumed
    already proved, and distributing or rechecking their proofs is outside
    this work. This replaces the earlier requirement to distribute both source
    representations and removes the objection to shared-library distribution.
    Verification of the consumer is conditional on these external contracts
    being true; the pipeline does not establish library conformance itself.

    *Remaining clarification:* “this particular library” should mean the
    actual dependency version used by the program, with its contracts supplied
    as trusted inputs outside agent authority. The agent must not edit those
    contracts or substitute a different dependency/contract pair to complete
    a proof. This makes the new assumption compatible with R1.3's prohibition
    on agent-introduced axioms and R1.4's proof-only edit policy.

    State what happens to this assumption on a dependency update: conformance
    of the new version to the contracts must be assumed explicitly again or
    established separately; it does not follow from verification of the old
    version. If the contracts change, dependent proofs must be reconsidered
    under the reuse policy tracked in R1.2/R1.13. No hashes, packaging format,
    proof certificates, or library-verification implementation are requested.

    Terminology boundary, with call obligations remaining in R1.9:
    treating a contract as trusted does not make its postcondition an
    unconditional fact. A caller must establish its precondition and required
    permissions before relying on its postcondition for that call. Trusting
    the library body does not discharge the caller's obligations.
  ]
  #answer[]
]
