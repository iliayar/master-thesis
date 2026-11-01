#import "@preview/marge:0.1.0": sidenote

#set heading(numbering: "1.")

#set page(margin: (right: 5cm))
#set par(justify: true)

#let sidenote = sidenote.with(numbering: "1", padding: 1em)

#align(center)[
  #title[Cangjie automatic code verification using LLM agents]
]

#let note(body) = [
  #box(inset: 0.5em, stroke: gray, width: 100%)[#text(gray)[#body]]
]

// BEGIN AGENT REVIEW HELPERS
#let expand-closed-issues = false
#let issue-statuses = (
  "R1.1": "open",
  "R1.2": "open",
  "R1.3": "closed",
  "R1.4": "open",
  "R1.5": "open",
  "R1.6": "open",
  "R1.7": "open",
  "R1.8": "open",
  "R1.9": "open",
  "R1.10": "open",
  "R1.11": "open",
  "R1.12": "open",
  "R1.13": "open",
)
#let global-issues = ("R1.1", "R1.2")
#let issue-color(status) = if status == "closed" { rgb("#18703a") } else { rgb("#b42318") }
#let issue(id, kind: "question", body) = {
  let status = issue-statuses.at(id)
  let color = issue-color(status)
  block(width: 100%, inset: 0.7em, stroke: 0.5pt + color, breakable: true)[
    #set text(fill: color)
    #set par(justify: false)
    #metadata((status: status))#label("review-" + id)
    *Review #id — #kind — #status*
    #if status != "closed" or expand-closed-issues [

      #body
    ]
  ]
}
#let related(ids, body) = {
  let ids = if type(ids) == str { (ids,) } else { ids }
  let statuses = ids.map(id => issue-statuses.at(id))
  if ids.any(id => issue-statuses.at(id) == "open" and not global-issues.contains(id)) {
    highlight(fill: issue-color("open").lighten(90%), body)
  } else {
    body
  }
  super(ids.zip(statuses).map(((id, status)) =>
    text(fill: issue-color(status), link(label("review-" + id), [#id]))
  ).join([, ]))
}
#let options(body) = [*Alternatives:* #body]
#let answer(body) = block[*Author answer:* #body]
#let followup(body) = block[*Reviewer follow-up:* #body]
// END AGENT REVIEW HELPERS

= Abstract

#related("R1.1")[The formal verification becoming relatively cheap in terms of proving work with LLM agents are progressing. This may allow to spread the usage of code verification by offloading all proof related work to agents, while developer only need to specify high level contract.] #related("R1.10")[The main part of it is allow any user who is unfamiliar with practical verification to gain benefits from it. The current work is going to do it by keeping the proofs and some conditions, preconditions separate from the actual code.]

Also we try to tackle the another problem: proofs maintaining. #related("R1.2")[The general idea is propagate source code changes to proof language level and adapting new preconditions and postconditions to old ones as much as possible, thus avoiding the need to modify proofs of all dependent.]

= Design

We will use Viper#footnote[https://www.pm.inf.ethz.ch/research/viper.html] as intermediate verification language#sidenote[There is a bunch of IVL like Dafny, Why3. Viper has better support for heap through permissions]. #related(("R1.3", "R1.4"))[While it's seems more straightforward to translate Cangjie directly to Viper, and give the agent actual Viper code, but it's hard to guarantee that agent will not introduce extra axioms or `inhale` permissions. So it's been decided to introduce additional level, which is approximately the Cangjie but with additional verification related constructions, such as post(pre)-conditions, predefined axioms, that agent cannot change. Let's call this language _FormalCangjie_. It must be be impossible for agent to prove an invalid program using these constructions]

#related("R1.5")[To correctly propagate and avoid unnecessary reproving both the intermediate and proof language sources need to be distributed along side the library code/artifacts]#sidenote[#related("R1.5")[Those would eliminate the ability to distribute only _shared libraries_ because it may contain changed contracts]].

#issue("R1.3", kind: "inconsistency")[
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

#issue("R1.4", kind: "hole")[
  *What is trusted, and what can the LLM change?*
  Define the end-to-end claim: verification success implies which property of
  which Cangjie program, under which assumptions? Identify the trusted parts
  (translation, verification backend, external specifications, and the binding
  to the executed artifact). State whether the LLM may alter executable source,
  translation rules, dependency specifications, or only proof annotations.
  A valid proof of a modified program is not a proof of the original program.
  This needs an authority boundary, not an implementation design.
  #answer[]
]

#issue("R1.5", kind: "question")[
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

== Cangjie subset

Off-course supporting all Cangjie features is a huge work, so this work is focused on small subset:
- #related("R1.6")[Only value-typed variables: primitives and structs.]
- #related("R1.6")[Functions and struct methods]
- #related("R1.6")[Regular constructions `if`, `while`, etc.]

#related("R1.13")[This is required to firstly test the whole pipeline.] #related("R1.7")[The second iteration will also include classes]#sidenote[Classes would require to deal with memory permissions which may be quite hard], #related("R1.7")[as it the fundamental feature, the absense of which will prevent the use of standard library almost completely. So the classes must be considered from very start. So the classes must be considered from very start.]

#issue("R1.6", kind: "hole")[
  *What exactly is admitted by the first subset?*
  “Primitives”, “structs”, and “etc.” do not define a semantic boundary.
  Decide which numeric types and overflow behavior, struct copy/mutation
  behavior, recursion, and abnormal exits are included. State whether structs
  may contain references, and whether calls to code outside the subset are
  rejected or depend on explicit trusted specifications. Unsupported constructs
  must not silently become unconstrained or assumed-correct operations.
  A small explicit subset with rejection outside it is sufficient; full
  language support is not required.
  #answer[]
]

#issue("R1.7", kind: "question")[
  *What does the second iteration commit to beyond merely accepting classes?*
  Classes alone do not establish standard-library coverage: selected APIs may
  also require other language features and verified or trusted library contracts.
  Which representative class-based programs or APIs are in scope, and is their
  support a thesis deliverable or future work? State the intended boundary for
  aliasing, inheritance/dynamic dispatch, and concurrency; these determine the
  proof obligations even before a translation strategy is chosen.
  Detailed class translation proposals can remain deferred to the notes.
  #answer[]
]

== Intermediate Cangjie dialect

The Cangjie source code will be firstly translated into FormalCangjie extension which will allow the use of proof related constructions. These must be separated into two categories: the one that users actually wants, these are written in FormalCangjie by hand#sidenote[These are the actual statements about code contract, which user wants to be checked], and #related("R1.9")[the other ones that are generated by translator or agent]#sidenote[These are the technical contracts and invariants that verifier will use]. #related("R1.8")[The statements of the first category can only be modified by user, so it must be indicated as such in some way.]

#related("R1.4")[FormalCangjie is needed mostly for this separation and as a guardrail for agent.] This will be stored in some structured format. #related("R1.8")[User's annotations can be written as specially formatted comments in Cangjie code.]

FormalCangjie will additional have compared to Cangjie:
- Loop invariants, assertions
- #related("R1.3")[Sound set of predefined axioms with respect to Cangjie semantics]
- #related(("R1.9", "R1.10"))[Functions preconditions, postconditions, classes invariants.]

 #related("R1.3")[Agent must not be able to introduce new axioms or other kinds of assumptions. Proofs will be done only with predefined and constructions, which are sound with respect to Cangjie language semantics. These ideally should be proved separately, but this is not a scope of actual work and remains a trusted base.]

#issue("R1.8", kind: "hole")[
  *Who owns each obligation, and what makes that ownership authoritative?*
  An annotation marked “user-owned” is not protected if the LLM can relabel,
  remove, move, or detach it from the declaration it constrains. Translator
  obligations and LLM suggestions also have different authority despite sharing
  the second category. What is the authoritative user specification, how is its
  association with source preserved across edits, and who approves changed
  obligations when a declaration is renamed, removed, or split?
  The answer should define ownership and approval rules, not a storage format.
  #answer[]
]

#issue("R1.9", kind: "hole")[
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
  #answer[]
]

#issue("R1.10", kind: "question")[
  *What does “verified” promise besides a postcondition on normal return?*
  Choose whether the claim includes termination, runtime-error freedom, and
  exceptional exits. Partial correctness alone can admit a diverging function
  without establishing that it ever returns a result. Also, separation of proof
  text does not remove the need for someone to specify intended behavior:
  what must a verification-unfamiliar user supply and approve, and what remains
  an explicitly trusted assumption rather than a checked property?
  #answer[]
]

== Translation from Cangjie to FormalCangjie

#note[
  This is currently the highly underdeveloped part. I suggest taking a look at similar projects that are built on top of Viper:
  - https://github.com/viperproject/gobra. The overview extract from source in `assets` directory. Also has paper but it's not very descriptive.
  - https://github.com/marcoeilers/nagini. Has a comprehensive paper, also in `assets`.
]

#related("R1.11")[The first subset is translated almost as is.]

#note[
  How to translate the second subset (classes)?
]

#issue("R1.11", kind: "hole")[
  *What is preserved by the first translation, including after LLM edits?*
  “Almost as is” does not state a correctness obligation. Specify how the
  executable meaning and user obligations of Cangjie relate to FormalCangjie,
  and why adding proof constructs cannot change executable behavior. Explain
  what is regenerated or invalidated when source changes so that verification
  cannot silently refer to a stale body or an obligation attached to the wrong
  declaration. This is a translation contract, not a request for implementation.
  #answer[]
]

== Translation from FormalCangjie to Viper

#related("R1.12")[The first subset is translated almost as is.]

#note[
  How to translate the second subset (classes)?
]

#issue("R1.12", kind: "hole")[
  *Which semantic differences must the Viper encoding account for?*
  Viper's mathematical integers do not automatically model bounded Cangjie
  integer operations. For example, proving that increment increases a value
  requires accounting for the source type's boundary behavior. State the
  relationship between source executions and Viper executions, including
  numeric operations, struct updates, control flow, and failures admitted by
  R1.6. Which obligations establish this relationship, and which parts remain
  trusted? Unsupported semantics should not be justified by textual similarity.
  #answer[]
]

#issue("R1.13", kind: "hole")[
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

// BEGIN AGENT GLOBAL ISSUES
= Global issues for future sections

These open issues are explicitly deferred and do not block the current review
cycle. They will be revisited when their destination sections are written.
The groups below track review obligations, not thesis content.

== Evaluation

#issue("R1.1", kind: "hole")[
  *What result will demonstrate cheaper proof maintenance?*
  The abstract assumes that LLMs make verification cheap, but separates neither
  initial specification work from maintenance nor human effort from model cost.
  What is the primary measurable claim, the comparison baseline, and the set of
  source changes on which it will be evaluated? Count failed repairs and human
  specification decisions as well as successful automated repairs. How will
  correctness requirements be held fixed so that weakening them cannot count as
  cheaper maintenance?
  #options[
    + Compare manual and LLM-assisted repair under the same verification pipeline.
    + Compare the proposed contract-preserving repair with full dependent
      re-verification, recording human intervention and verification work.
  ]
  #answer[I don't think this is a question to cover in abstract (is it?), this part is for evaluation. But answering the question we are moving to completely removing human interaction with proofs itself, original contracts off-course are written by human (or at least reviewed). And yes for the maintenance we will need to compare with reverification of failed proofs without knowledge about previous specific function's contracts]
  #followup[
    *Deferred to Evaluation — open, nonblocking.*
    Agreed: the evaluation protocol does not belong in the abstract. The revised
    text now distinguishes proof work delegated to the LLM from high-level
    contracts supplied by the developer, consistent with your answer. Treat
    eliminating human proof interaction as the research objective, not an
    already established result.

    Your proposed comparison is recorded: repair without knowledge of the
    changed function's previous contracts. When writing Evaluation, specify
    exactly what source, contracts, prior proofs, and resources each approach
    receives, and how failed proofs are identified. Define the change set,
    human intervention and model-cost measures, failure reporting, and fixed
    correctness requirements. These remaining questions are deferred, not
    requests for additional abstract detail.
  ]
  #answer[]
]

== Implementation

#issue("R1.2", kind: "hole")[
  *When is adapting a changed contract to the old contract actually possible?*
  For the value-only case, an unchanged caller relying on an old contract needs
  the replacement to accept every previously allowed input and preserve every
  promised outcome. For example, changing a precondition from `x >= 0` to `x > 0`
  breaks a caller passing zero; no proof-only adaptation fixes that behavior.
  State the compatibility obligation (including effects once classes exist)
  and what happens when it fails.
  #options[
    + Preserve a stable public contract and repair only internal proofs; reject
      incompatible changes unless the user explicitly revises the contract.
    + Permit contract evolution and invalidate the affected dependent proofs;
      avoiding dependent repair is then conditional, not universal.
  ]
  #answer[I also don't think this is a question for abstract, but more for the implementation. Regarding the question I've added "as much as possible". Off-course we cannot fix any dependent proof when contracts changes, but we gonna try to minimize it. This is actually hypothesis we gonna test]
  #followup[
    *Deferred to Implementation — open, nonblocking.*
    Agreed: the compatibility rule and failure policy need not be detailed in
    the abstract. Your “as much as possible” qualification is consistent with
    minimizing dependent-proof changes rather than guaranteeing their
    elimination. This is a hypothesis whose effectiveness belongs in Evaluation
    (R1.1), not a resolved compatibility result.

    When writing the contract-maintenance part of Implementation, define when
    an old caller contract remains valid and what happens when compatibility
    cannot be established: dependent re-verification/repair, rejection of the
    change, or a user-approved contract revision. A failed attempt to prove
    compatibility need not mean that the change is actually incompatible.
    Keep the explanation at the level of obligations and workflow, consistent
    with this document's exclusion of implementation details. No choice among
    these policies has been inferred from your answer.
  ]
  #answer[]
]
// END AGENT GLOBAL ISSUES
