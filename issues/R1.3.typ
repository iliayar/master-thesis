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
    *Closed.*
    Accepted:
    + `inhale`/`exhale` are not exposed as unrestricted FormalCangjie
      constructs. The agent cannot change predefined axioms or add axioms or
      other assumptions.
    + Predefined axioms and constructions must be sound with respect to
      Cangjie semantics. They are a trusted base; proving them sound is outside
      this work, so the guarantee is conditional on them.
    + For early experiments, the user (not the agent) may opt a package out of
      verification; its contracts become user-authorized axioms. Dependent
      proofs are conditional on them, and an inconsistent set makes
      verification vacuous.

    Rejected as insufficient: a new surface language alone, calling axioms
    “built-in” or “non controversial”, or requiring only consistency. A
    consistent theory can still model the wrong source behavior, and a fixed
    theory does not stop a local `inhale false` from removing a failing path.

    History: reopened when the unsupported-package policy contradicted the
    predefined-only trusted base; closed again after the author explicitly
    chose user-provided axioms. Released-library contracts (R1.5) are a
    separate source of assumptions.
  ]
]
