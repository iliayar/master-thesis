#let history(options, answer, followup) = [
  *How does FormalCangjie remove the bypass that motivates it?*
  The design rejects direct Viper editing because of axioms and `inhale`, yet
  proposes exposing `inhale` again. An unrestricted `inhale false` makes the
  remaining path infeasible rather than proving the desired result. Merely
  changing the surface language does not remove that capability.
  Which constructs may the LLM propose, and what obligation justifies every
  added assumption or permission?
  #options[
    + Expose proof obligations only to the LLM; reserve assumption-producing
      operations for trusted translation rules with stated preconditions.
    + Allow restricted proof constructs whose effects are checked against
      explicit sound rules; reject arbitrary assumptions and axioms.
  ]
  #answer[We will probably have to have some builtin axioms, which off-course must be consisten]
  #followup[
    *Closed again after the experimental trust policy was made explicit.*
    The author revised the document rather than adding further answers.
    The earlier Design and dialect text resolved the original agent-bypass
    concern with these accepted decisions:
    + `inhale`/`exhale` are no longer exposed as unrestricted FormalCangjie
      constructions. The agent cannot change predefined axioms or introduce
      new axioms or other assumptions.
    + Predefined axioms and constructions are explicitly required to be sound
      with respect to Cangjie semantics. They form a trusted base; formally
      proving that foundation sound is outside this work.

    Rejected as insufficient: merely introducing a new surface language,
    calling axioms “built-in” or “non controversial”, requiring consistency
    alone, or stating that invalid programs must be impossible to prove
    without defining the authority boundary. A consistent theory can model
    the wrong source behavior; a fixed theory alone does not prevent a local
    `inhale false` from eliminating a failing path.

    The accepted guarantee is conditional on the trusted foundation, not a
    claim that this work proves its soundness. The detailed axiom catalogue
    need not appear in this overview. The broader trust boundary and
    translation obligations remain tracked in R1.4, R1.11, and R1.12.

    The unsupported-package policy initially conflicted with the predefined-only
    description of the trusted base, so this issue was reopened. The author has
    now explicitly chosen user-provided axioms for early experiments, and the
    dialect prose identifies the first-version exception as contracts for
    packages that will not be verified. This distinguishes trusted packages
    from checked implementations and resolves the overview-level inconsistency.

    Accepted: users, not the agent, authorize these assumptions. Proofs that
    depend on them remain conditional on their truth for the source package.
    An inconsistent user-supplied axiom set can make verification vacuous;
    permission to experiment with such assumptions is not a soundness proof.
    The prohibition on agent-added or agent-modified assumptions remains
    unchanged. R1.8/R1.9 track ownership protection and safe use of contracts.
    R1.5's trusted released-library policy remains a distinct source of
    assumptions; it does not certify experimental local package axioms.
  ]
]
