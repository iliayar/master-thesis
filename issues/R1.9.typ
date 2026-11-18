#let history(options, answer, followup) = [
  *Can generated “technical” contracts change what is being proved?*
  Protecting the text of a user postcondition is insufficient if the LLM can add
  `requires false`, strengthen its precondition to exclude failing inputs, or
  weaken a helper's contract without invalidating callers. Such a proof may
  succeed while no longer establishing the user's intended claim.
  Which generated annotations are merely proof aids, which change the accepted
  interface, and what must be proved before each is accepted? Include entry
  points without verified callers and contracts for external or bodyless code.
  #options[
    + Keep public assumptions and guarantees user-controlled; generated helper
      contracts require verified bodies and discharge at every relevant call.
    + Allow inferred public contracts only as proposals requiring explicit user
      approval before they become part of the verified claim.
  ]
  #followup[
    *Partially resolved — contract insertion restricted; proof rules remain.*
    Agent pre/postconditions are now restricted to functions without
    user-required contracts. This excludes directly adding a stronger
    precondition to a function whose contract is user-owned.
    The remaining policy must cover inferred helpers and entry points without
    such contracts: generated helper contracts need verified bodies and
    discharged caller obligations, while an inferred entry precondition must
    not silently narrow the claimed input domain. For example, `requires false`
    can make an otherwise unconstrained entry point vacuously verified.

    *Trusted packages: package opt-out clarified; caller obligations remain.*
    The revised subset now explicitly opts the package out of verification
    and treats its contracts as user-defined axioms. This resolves the earlier
    ambiguity about what is skipped, consistently with the experimental trust
    decision in R1.3.

    The original contract-safety question remains: using a trusted contract
    must still require a verified caller to establish the callee's
    preconditions and required permissions before relying on its postcondition.
    Trusting a function with `requires x > 0` does not authorize a verified
    caller to invoke it with `x = 0`. The opt-out remains user-owned, not a
    repair action the agent can take. No proof of the unsupported package
    implementation is requested.
  ]
  #answer[ Didn't read much, about the `requires false`: it's stated that llm cannot change contracts of function if user specified some already, so all required contracts are preserved. The agent indeed can set `requires false` on some other function, but then this functions could not be called from anywhere in this package, so it's always useless ]
  #followup[
    *Closed — the author's modular-verification argument is accepted.*
    The answer correctly identifies the relevant boundary: an agent-generated
    `requires false` cannot make a reachable call from a verified caller pass.
    The caller must establish the callee's precondition. An unreachable call
    can satisfy that obligation vacuously, which does not invalidate a claim
    about reachable executions. Thus “always useless” is stronger than needed:
    the important property is that this cannot bypass the user's requirements.

    The revised dialect already prohibits adding pre/postconditions to functions
    with user-required contracts and protects user and translator obligations.
    The Overview promises that user-specified requirements are met; it does not
    promise useful inferred contracts or unrestricted inputs for every function.
    My earlier entry-point objection was too broad for that stated guarantee.
    A vacuous contract on an otherwise unconstrained function is not itself a
    counterexample to a protected user claim. No blanket ban on `requires false`
    or mandatory user contract on every exported function is required.

    The subsequent source revision further restricts agent-added pre/postconditions
    to non-public functions without user-required contracts. Public functions
    are therefore protected even when the user has not supplied a contract.
    This is a stricter authority policy, consistent with the original closure;
    it is not a new permission to alter contracts on non-public functions that
    already carry user requirements. R1.8 and R1.9 remain closed.

    This argument uses ordinary modular verification: a generated contract for
    a checked implementation must be established from its body, under its
    precondition; callers must establish that precondition and the required
    permissions before using the postcondition. Generated postconditions are
    not free axioms. This agrees with the existing sound-construction policy,
    the prohibition on agent-added assumptions, and the distinction between
    checked packages and explicitly user-trusted packages. Trusting a package
    or a released library discharges the body-conformance premise only, not
    the caller's precondition or permission obligations.

    The answer and current source therefore agree at the design level.
    The earlier public-contract approval alternatives remain alternatives,
    not additional requirements selected by the author. Enforcement by the
    translations remains in R1.11/R1.12, complete checking and invalidation of
    stale results in R1.13, and the precise runtime/termination guarantee in
    R1.10. Closure does not certify an implementation of those checks.
  ]
]
