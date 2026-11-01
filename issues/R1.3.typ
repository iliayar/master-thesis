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
    *Still open: built-in axioms are possible, but the bypass boundary is not
    yet specified.*
    A fixed, trusted set of built-in axioms is compatible with the goal; the
    objection is not to all axioms. Your revised dialect bullet makes that
    direction clearer. Three points remain:

    + *Consistency is not semantic correctness.* A theory in which an
      uninterpreted model function `f()` equals zero can be consistent while
      the Cangjie function it is meant to represent returns one. The axioms
      must be justified for the intended source semantics, not merely have
      some model or be “non controversial”. State which semantic justification
      is trusted and which is proved; the detailed axiom catalogue can wait.
    + *Built-in does not yet define authority.* Can the LLM introduce or alter
      axioms, their definitions, or arbitrary assumptions? A fixed consistent
      background theory does not prevent a local `inhale false` from making
      a path infeasible. Specify whether assumption-producing constructs are
      reserved for trusted translation rules, or exposed only through
      restricted constructs with explicit proof obligations.
    + *The two source passages still disagree in scope.* The dialect list now
      mentions built-in axioms instead of `inhale`/`exhale`, but the Design
      paragraph still lists `inhale`/`exhale` as FormalCangjie constructions
      without restricting who may use them. Clarify both passages: are these
      translator-only operations or LLM-accessible constructs?

    Recommended boundary: the LLM may propose proof annotations, but may not
    add or change the trusted axiom theory or inject arbitrary assumptions.
    Assumption-producing operations arise only from specified sound translation
    or proof rules. If this is your choice, record it in the author text;
    alternatively, describe the restricted LLM-facing rules you intend.
    This authority decision belongs in the current design, even if its
    implementation and the individual axioms are specified later.
  ]
  #answer[]
  #followup[
    *Rechecked against the revised prose: partial resolution; still open.*
    The original inconsistency is resolved: Design no longer lists
    `inhale`/`exhale` as available FormalCangjie constructions, and now explicitly
    prevents the agent from changing predefined axioms. The dialect list agrees
    with that change. The earlier claim that these passages expose conflicting
    interfaces is therefore no longer current.

    Two points from the previous review remain; neither requires an axiom
    catalogue or implementation details here:
    + Does “cannot change” also prohibit adding new axioms and arbitrary
      unchecked assumptions? State that the agent cannot extend the trusted
      theory or introduce assumptions outside specified sound rules.
    + Are the predefined axioms trusted to be valid for the intended Cangjie
      semantics, or will that correspondence be proved? “Consistent and non
      controversial” still does not establish this. An explicit trusted
      semantic assumption is an acceptable boundary, provided it is not
      presented as something verified by the pipeline.

    “It must be impossible ... to prove an invalid program” states the intended
    soundness property, but does not by itself settle these two decisions.
    Once they are explicit in the author text, the detailed rules and axiom
    justification can be handled in their later sections; they need not be
    developed in this overview.
  ]
  #answer[]
  #followup[
    *New paragraph reviewed: authority resolved; one clarification remains.*
    The explicit ban on new axioms and other assumptions resolves the remaining
    agent-authority question. Using only predefined, human-checked constructions
    establishes the intended trusted baseline. A formal justification of that
    baseline may remain outside this work's scope.

    The paragraph still describes the required property only as consistency.
    Please make explicit that the trusted constructions are also assumed sound
    for the intended Cangjie semantics. This is the remaining distinction from
    the previous review, not a request to prove the theory here.
    Suggested statement, if it matches your decision:
    “The pipeline assumes that the predefined axioms and proof rules are sound
    with respect to the supported Cangjie semantics. They are human-reviewed;
    formally proving this soundness is outside the scope of this work.
    The verification guarantee is conditional on this trusted foundation.”

    With that qualification in the author text, R1.3 can close at the design
    level. The detailed translation obligations remain in R1.11 and R1.12.
  ]
  #answer[]
  #followup[
    *Closed at the design level.*
    The revised dialect list and paragraph now explicitly require soundness
    with respect to Cangjie semantics and identify the predefined constructions
    as a trusted base whose formal justification is outside this work.
    Together with the prohibition on new axioms or assumptions and the
    overview's prohibition on changing predefined axioms, this resolves R1.3.
    The guarantee is conditional on that trusted base, not a claim that this
    work proves its soundness. The broader trust boundary and translation
    obligations remain tracked separately in R1.4, R1.11, and R1.12.
  ]
]
