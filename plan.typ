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
#set raw(syntaxes: "assets/cangjie.sublime-syntax")
#let expand-closed-issues = sys.inputs.at("expand-closed-issues", default: "false") == "true"
#let issue-statuses = (
  "R1.1": "open",
  "R1.2": "open",
  "R1.3": "closed",
  "R1.4": "closed",
  "R1.5": "closed",
  "R1.6": "closed",
  "R1.7": "closed",
  "R1.8": "closed",
  "R1.9": "closed",
  "R1.10": "closed",
  "R1.11": "closed",
  "R1.12": "open",
  "R1.13": "open",
  "R2.1": "closed",
  "R2.2": "closed",
  "R2.3": "closed",
  "R2.4": "closed",
  "R2.5": "closed",
  "R2.6": "closed",
  "R2.7": "open",
)
#let global-issues = ("R1.1", "R1.2")
#let issue-color(status) = if status == "closed" { rgb("#18703a") } else { rgb("#b42318") }
#let issue(id, kind: "question", summary: none, body) = {
  let status = issue-statuses.at(id)
  let color = issue-color(status)
  block(width: 100%, inset: 0.7em, stroke: 0.5pt + color, breakable: true)[
    #set text(fill: color)
    #set par(justify: false)
    #metadata((status: status))#label("review-" + id)
    *Review #id — #kind — #status*
    #if status != "closed" or expand-closed-issues [
      #if status == "closed" and summary != none { block(summary) }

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
#let external-issue(id, kind: "question", summary: none) = {
  import ("issues/" + id + ".typ") as issue-file
  issue(id, kind: kind, summary: summary, issue-file.history(options, answer, followup))
}
// END AGENT REVIEW HELPERS

= Abstract

#related("R1.1")[The formal verification becoming relatively cheap in terms of proving work with LLM agents are progressing. This may allow to spread the usage of code verification by offloading all proof related work to agents, while developer only need to specify high level contract.] #related("R1.10")[The main part of it is allow any user who is unfamiliar with practical verification to gain benefits from it. The current work is going to do it by keeping the proofs and some conditions, preconditions separate from the actual code.]

Also we try to tackle the another problem: proofs maintaining. #related("R1.2")[The general idea is propagate source code changes to proof language level and adapting new preconditions and postconditions to old ones as much as possible, thus avoiding the need to modify proofs of all dependent.]

= Overview

We will use Viper#footnote[https://www.pm.inf.ethz.ch/research/viper.html] as intermediate verification language#sidenote[There is a bunch of IVL like Dafny, Why3. Viper has better support for heap through permissions]. #related(("R1.3", "R1.4"))[While it's seems more straightforward to translate Cangjie directly to Viper, and give the agent actual Viper code, but it's hard to guarantee that agent will not introduce extra axioms or `inhale` permissions. So it's been decided to introduce additional level, _FormalCangjie_, which is approximately the Cangjie but with additional verification related constructions, such as post(pre)-conditions, predefined axioms.]

#related("R1.4")[
  The whole pipeline than looks like:
  - Cangjie code is translated to FormalCangjie
  - Agent tries to proof required user assertions by editing allowed segments of FormalCangjie: invariants, #related("R1.9")[additional post(pre)-conditions], adding asserts.
  - #related("R1.13")[FormalCangjie is translated to IVL and runs the verification engine. If engine can't show the satisfiable solution, then agent tries to modify FormalCangjie again with provided diagnostics.]

  In this situation we have to rely on correctness of translation of Cangjie to FormalCangjie, soundness of its constructions, axioms and translation to IVL with respect to Cangjie semantics and the correctness of actual verification backed, i.e. Viper. The formal proofs of translation and soundness are not part of this work. The user will specify the requirements on high level, in Cangjie code and the success of verification pipeline would mean these requirements are met#sidenote[And will be met in runtime, assuming the compiler is correct]. So the agent will only be able to modify the moving parts of verification related  parts FormalCangjie, i.e. those that are not specified by user and required only for verification engine to finish.
]

#related("R1.5")[When user's code uses some libraries, they may want to use facts#sidenote[The contracts of library's functions] declared in these libraries. The distribution of proofs is out of scope of this work, so assertions from external libraries are just treated as axioms, assuming these are already proved for every library version that is available for use.]

#external-issue("R1.3", kind: "inconsistency", summary: [
  Agent-authored assumptions remain forbidden. Early experiments explicitly
  allow user-owned contracts for unverified packages; dependent proofs are
  conditional on these trusted assumptions.
])

#external-issue("R1.4", kind: "hole", summary: [
  The trusted-base and edit-authority boundary remains accepted. The former
  mandatory wrapping policy is superseded by throwing/wrapping source semantics;
  R1.6 requires overflow-absence proofs only for the default throwing policy.
])

#external-issue("R1.5", kind: "question", summary: [
  Every usable library release is assumed verified against its contracts.
  Proof distribution and rechecking are out of scope; agent authority, caller
  obligations, and proof reuse remain governed by their existing review issues.
])

== Cangjie subset

Off-course supporting all Cangjie features is a huge work, so this work is
focused on #related("R1.6")[small subset]: 
- #related(("R1.4", "R1.6", "R1.12"))[`Int64`, `UInt64` for signed and unsigned 64-bit integers, similarly 32-bit integers. Arithmetic operations respects functions annotation: default --- runtime error on overflow, `@OverflowWrapping` --- wrapping arithmetic operations. Because runtime errors are not generally supported, arithmetic operations in functions with default behaviour will require evidence of overflow absence]. Also `Bool`
- #related("R1.7")[Class types with regular Cangjie semantics, no inheritance except direct
  interfaces implementation, no default implementations in interfaces.]
- Struct types with regular Cangjie semantics, i.e. copy, mutability,
  with fields of primitive, value or class types.
- Enum types with regular immutable Cangjie semantics.
- Top-level functions with regular Cangjie semantics, e.g. recursion allowed.
  Regular constructions like `if`, `let`/`var`, `while`, `for`, `match`.
- Constructors and methods would be translated to regular functions, preserving original semantics. Additional struct/class initialization construction must be introduced.
- Exception as the whole are not supported, i.e. no any associated constructions.

Each package is verified independently. If package contains unsupported
constructions then it can't be automatically verified: the user must
#related(("R1.3", "R1.9"))[explicitly specify that this package should skip
verification stage, thus the contract specified in this packages becomes user
defined axioms.] #related("R1.10")[Despite exceptions features are not
included, but some runtime errors, like zero division, are still possible. For
such operation the proof for it's correctness will be required, e.g. non zero
denominator. The termination of functions is not checked.]

This is required to firstly test the whole pipeline #related("R1.7")[and to make sure the most fundamental features are present. After it other features could be designed and implemented. This next step is optional and will be decided after the first one is implemented and tested.]

#external-issue("R1.6", kind: "hole", summary: [
  Default throwing arithmetic requires proof that overflow cannot occur.
  `@OverflowWrapping` permits wraparound; both policies still require a nonzero
  divisor. Exception constructs remain excluded.
])

#external-issue("R1.7", kind: "question", summary: [
  The listed subset, including classes, is the current deliverable. Further
  features are optional and selected after implementation and testing; no
  broad standard-library coverage or committed second iteration is claimed.
])

== Intermediate Cangjie dialect

The Cangjie source code will be firstly translated into FormalCangjie extension which will allow the use of proof related constructions. These must be separated into three categories: #related("R1.8")[the one that users actually wants, these are written in Cangjie by hand and translated to FormalCangjie with corresponding annotation.]#sidenote[These are the actual assertions about code contract, which user wants to be checked], #related("R1.8")[the other ones that are generated by translator], and #related("R1.9")[ones generated by the agent]. #related("R1.8")[The statements of the first category can only be modified by user, so the agent must not be allowed to modify statements of the first and second category. To be sure no user contracts or translator generated contracts are changed, the agent is allowed to modify FormalCangjie code only in structural way:]
- #related("R1.8")[add additional assertions]
- #related("R1.8")[specify loop invariants]
- #related(("R1.8", "R1.9"))[adding post/pre-conditions to non-public functions without user required contracts]

#related("R1.4")[FormalCangjie is needed mostly for this separation and as a guardrail for agent.] This will be stored in some structured format. #related("R1.8")[User's annotations are written as special annotations Cangjie code.] #related(("R1.8", "R1.11"))[When code is changed in worst case modified functions is regenerated and must be reproved.] The optimizations for preserving some agent generated annotations are allowed and are implementation details.

#related("R2.1")[FormalCangjie will additional have compared to Cangjie:]
- Loop invariants, assertions
- #related("R1.3")[Sound set of predefined axioms with respect to Cangjie semantics]
- #related(("R1.9", "R1.10"))[Functions preconditions, postconditions, classes invariants.]

 #related("R1.3")[Agent must not be able to introduce new axioms or other kinds of assumptions. Proofs will be done only with predefined and constructions, which are sound with respect to Cangjie language semantics. These ideally should be proved separately, but this is not a scope of actual work and remains a trusted base. Additionally in the first version user's will be able to add custom axioms in Cangjie code, i.e. contracts for packages that would not be verified, to cover unsupported language features.]

#external-issue("R1.8", kind: "hole", summary: [
  User/translator obligations protected by restricted structural edits;
  revised source remains authoritative through regeneration and reproving.
])

#external-issue("R1.9", kind: "hole", summary: [
  Agent-added contracts restricted to non-public functions without user contracts.
  Checked bodies establish contracts; callers discharge preconditions and
  permissions, including for trusted callees.
])

#external-issue("R1.10", kind: "question", summary: [
  Partial correctness without executable termination checks; admitted
  potentially failing operations require safety proofs, including nonzero divisors.
])

== FormalCangjie

FormalCangjie will be a superset of semantically checked and desugared
described above subset of Cangjie. #related("R2.2")[The main goal of this
representation is to restrict the agent by providing the less permissive proof
language comparing to Ciper that will not allow to derive contradiction, unless
the user introduces one themselves#sidenote[Due to this some additional
guardrails would be required to check for unsoundness presence].]

The FormalCangjie is represented as structured data, which
trivially mirrors the AST, plus semantic info. i.e. types, additionally
introduces verification related constructions#sidenote[The FormalCangjie can be
presented as Cangjie with all type annotations and macro annotations for
verification related constructions]. The ownership of contracts (i.e user
request and agent written) exists only as some attribute in structural
representation, it can be presented as just a comment in text representation
for user contracts:
- post(pre)-conditions
  ```cj
  @Requires[ assertion ]
  @Ensures[ assertion ]
  func foo(): ... { ... }
  ```
- asserts in code `@Assert( assertion )`
- #related("R2.5")[loop invariants
  ```cj
  while (...) {
    @Invariant( assertion )
    ...
  }
  ```]

  #related("R2.5")[The `assertion` can reference all variable that are already declared outside
  of loop and is required to hold in the beginning of each iteration.]
- #related("R2.5")[class invariants
  ```cj
  @Invariant[ assertion ]
  class C { ... }
  ```
  Class invariant is implicitly added to every pre- and post-condition of
  public method. To avoid checking invariant at every write to public fields,
  invariant cannot reference public class fields. Constructors `ensures` that
  the class invariant holds.]

  #related("R2.5")[Class invariant is guarantee to be _opaque_ to user by
  FormalCangjie, so it can contain deep permissions for private field
  reference's fields without exposing it to user. The invariants are unfolded
  in the beginning of each public class method.]
- #related("R2.7")[lemmas are written as functions with pre- and post-condition using `@Lemma`.
  Lemmas are always checked for termination in Viper, so the Viper's
  `decreases` counterpart `@Decreases` should be used. Unlike Viper's
  `decreases` FormalCangjie's one doesn't allow to specify `*` or `_` for divergent
  function.]
  ```cj
  @Lemma
  @Decreases
  @Requires[ assertion? ]
  @Ensures[ assertion? ]
  func foo() { ... }
  ```
- #related(("R2.1", "R2.6"))[axioms is similar to `@Lemma` but does not
  requiring proof from agent. `@Axiom` is only allowed to be written by the
  user
  ```cj
  @Axiom // attr:USER
  @Requires[ assertion ]  // attr:USER
  @Ensures[ assertion ] // attr:USER
  func user_axiom() {}
  ```]
- #related("R2.3")[predicates as analogue of Viper's predicate, but accepts Cangjie types
  ```cj
  @Predicate
  func pred() {
    assertion
  }
  ```]

#related("R2.3")[The `assertion` above indicated use of DSL for assertions, which is a Cangjie expression with mixture of Cangjie and Viper assertions:]
- #related("R2.3")[Viper's arithmetic operations with no overflow default semantic]
- #related("R2.3")[Cangjie's field, predicate functions and method. Viper's `acc` builtin for managing memory permissions, without implicit permissions]
- #related("R2.3")[`result`, `old` and other Viper's builtins (implementation defined).]
- #related("R2.3")[Existential and universal quantifiers with Viper's syntax over unbounded integeres]

#external-issue("R2.1", kind: "inconsistency", summary: [
  Structured data is canonical; ownership is an attribute; `@Axiom` is
  user-owned, predefined axioms stay in the translator's trusted base.
])

#external-issue("R2.2", kind: "mistake", summary: [
  “Less permissive than Viper”: the agent has no assumption-producing
  operations, so its constructs are checked; unsoundness checks for user
  assumptions are diagnostics.
])

#external-issue("R2.3", kind: "hole", summary: [
  Assertions use mathematical integer arithmetic and unbounded integer
  quantifiers. Field reads need available permissions; predicates, not lemma
  calls, may occur in contracts. Wrapping can be expressed arithmetically.
])

#external-issue("R2.5", kind: "hole", summary: [
  Loop invariants refer to outer variables and hold on each actual body entry,
  not unconditionally on exit. Constructors establish the opaque class
  invariant; public instance methods unfold it on entry and restore it on return.
])

#external-issue("R2.6", kind: "hole", summary: [
  User-owned, lemma-like axioms accepted; how they are called moved to R2.7.
])

#external-issue("R2.7", kind: "hole", summary: [
  Lemmas: a proof-only call erased from executable code; bodies limited to
  proof steps; termination is FormalCangjie's requirement (forbid `*` and `_`,
  measures for recursion); whether the agent may write lemmas.
])

== Translation from Cangjie to FormalCangjie

#related("R2.4")[The user contracts are written using macro annotations, as described above.
Code gets through semantic checks and get annotated with types, FormalCangjie
annotations are preserved. The result is exported in FormalCangjie structured
format.]

#related("R1.11")[The first subset is translated almost as is. Additional
verification related constructions are added, original code and its behavior is
preserved.]

#external-issue("R2.4", kind: "hole", summary: [
  Annotations must be resolved, typed, and attached to their declaration or
  loop as part of the trusted translation; the mechanism is implementation.
])

#external-issue("R1.11", kind: "hole", summary: [
  Behavior preservation is explicit. Existing edit restrictions protect contracts,
  and source changes require regeneration and reproving. Exact transformation
  rules are separate design work; formal translator proofs remain out of scope.
])

== Translation from FormalCangjie to Viper

#related("R1.12")[The first subset is translated almost as is.]

#note[
  How to translate the second subset (classes)?
]

#external-issue("R1.12", kind: "hole", summary: [
  Concrete Viper encoding rules remain open: throwing checks versus wrapping
  results, conversions and effective overflow policy, value structs/enums,
  class members, alias-preserving footprints, and interface checks.
])

#external-issue("R1.13", kind: "hole", summary: [
  Accept successful verification of all required current obligations, not a
  satisfying solution. Contract compatibility and dependent-proof policy belong
  to R1.2; annotation retention alone is not reuse of a verification result.
])

// BEGIN AGENT GLOBAL ISSUES
= Global issues for future sections

These open issues are explicitly deferred and do not block the current review
cycle. They will be revisited when their destination sections are written.
The groups below track review obligations, not thesis content.

== Evaluation

#external-issue("R1.1", kind: "hole", summary: [
  Deferred to Evaluation: define the maintenance comparison, costs, failures,
  and fixed correctness requirements. Open, nonblocking.
])

== Implementation

#external-issue("R1.2", kind: "hole", summary: [
  Deferred to Implementation: define contract compatibility and the policy
  when compatibility cannot be established. Open, nonblocking.
])
// END AGENT GLOBAL ISSUES
