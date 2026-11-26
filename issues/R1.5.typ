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
    Library contracts are assumed already proved; distributing or rechecking
    their proofs is out of scope. This replaces the earlier requirement to ship
    both source representations. Consumer verification is conditional on the
    contracts being true.

    Remaining: “this particular library” should mean the dependency version
    actually used, with contracts supplied outside agent authority; the agent
    must not edit them or swap the dependency to finish a proof. State what a
    dependency update does to this assumption. Trusting a contract does not
    make its postcondition unconditional: callers still establish its
    precondition and permissions (R1.9).
  ]
  #answer[If user can use library (i.e. it has some release (tag/version), then this library must have been already checked before release is created]
  #followup[
    *Closed at overview level.*
    Accepted premise: every usable release was verified against its contracts
    before release, so an updated dependency is covered by its own release
    check, not by the old version's proof. A tag alone is not evidence; the
    premise is the stated release policy. Agent restrictions from R1.3/R1.4
    apply unchanged. If a new release changes contracts, dependent proofs are
    reconsidered under R1.2/R1.13.
  ]
]
