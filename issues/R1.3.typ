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
    *Previously closed at the design level; reopened after the subset revision.*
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

    The new unsupported-package policy permits user-provided axioms, while the
    dialect text still says proofs use only predefined sound constructions.
    User-authorized assumptions are not themselves an LLM bypass, but they
    broaden the stated trusted base. Distinguish them from proved obligations
    and reconcile the predefined-only claim: verification using such axioms
    is conditional on their truth for the source package. Even an inconsistent
    author-supplied axiom set can make verification vacuous.

    Who authorizes these assumptions, and does the resulting guarantee state
    that the package is trusted rather than verified? The existing ban on the
    agent adding or changing assumptions must remain intact. R1.5 already
    permits trusted released-library contracts; it does not establish the
    truth of arbitrary new axioms for an unsupported local package.
  ]
  #answer[]
]
