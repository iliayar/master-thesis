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
    *Consolidated review of prose revisions — closed at the design level.*
    The author revised the document rather than adding further answers.
    The final Design and dialect text resolve the original concern:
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
  ]
]
