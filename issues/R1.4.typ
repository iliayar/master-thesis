#let history(options, answer, followup) = [
  *What is trusted, and what can the LLM change?*
  Define the end-to-end claim: verification success implies which property of
  which Cangjie program, under which assumptions? Identify the trusted parts
  (translation, verification backend, external specifications, and the binding
  to the executed artifact). State whether the LLM may alter executable source,
  translation rules, dependency specifications, or only proof annotations.
  A valid proof of a modified program is not a proof of the original program.
  This needs an authority boundary, not an implementation design.
  #answer[The trusted parts are translation to FormalCangjie, soundness of FormalCangjie itself and the verification backend. Agent will only be able to modify FormalCangjie, everything except requirements set by user in Cangjie, that will be specifically marked as such]
  #followup[
    *Partially resolved; remains open.*
    Accepted: the guarantee is conditional on a trusted base consisting of
    the Cangjie-to-FormalCangjie translation, the soundness of FormalCangjie
    constructions and predefined axioms with respect to Cangjie semantics,
    and Viper; formal proofs of these are outside this work. User-marked
    requirements are authoritative and cannot be changed by the agent, which
    may edit only parts needed for verification to finish. This agrees with
    R1.3.

    Remaining gaps in the revised Design text:
    + *Missing trusted component.* Viper checks the encoding of FormalCangjie,
      not FormalCangjie itself. That encoding is where `inhale`, axioms, and
      permission assumptions are emitted, so it is trusted too (its
      semantics-preservation obligations stay in R1.12). The text names only
      “the actual verification backend, i.e. Viper”.
    + *Executable code is not explicitly protected.* The answer says the agent
      may modify “everything except requirements set by user”. Read literally,
      this includes translated executable statements and translator-produced
      obligations, which would verify a different program. The prose's
      “moving parts” is narrower but undefined. State that the agent cannot
      edit Cangjie source or the executable part of FormalCangjie, and which
      constructs it may add or change: loop invariants, assertions, and which
      contracts (the latter constrained by R1.9).
    + *The boundary needs a checked enforcement point.* “Will only be able to
      modify” must not rely on the agent's cooperation or tool permissions.
      State the property that the final check enforces, for example:
      #options[
        + Regenerate the executable code and user requirements from the current
          Cangjie source on every run, and combine them with a separate,
          agent-editable proof layer; reject proof-layer entries that do not
          attach to the generated program.
        + Let the agent edit the complete FormalCangjie file, but before
          verification erase the agent-editable constructs and require the
          remainder to equal a fresh translation of the current Cangjie source
          with its user requirements.
      ]
    + *Claim scope.* “Success … would mean these requirements are met” should
      say for which program and under which assumptions: the Cangjie source
      revision that was translated, under Cangjie source semantics; whether
      the compiler and runtime are trusted or out of scope; and that unverified
      dependency and external contracts are assumptions the agent cannot
      change (their binding to the linked version stays in R1.5).
    + *Location of user requirements.* The new paragraph places them in
      Cangjie code, as does the dialect section's “specially formatted
      comments in Cangjie code”, but the dialect section also says they are
      “written in FormalCangjie by hand”. State which one is authoritative;
      ownership and preservation across edits stay in R1.8.
  ]
  #answer[In my world the regeneration of FormalCangjie is an absolutely obvious thing.]
  #followup[
    *Current assessment — clarify the scope of the guarantee.*
    Accepted at overview level: both translations are trusted; authoritative
    requirements originate in Cangjie; regeneration is confirmed by the author;
    and agent edits are limited to allowed verification segments, now explicitly
    listed as invariants, additional pre/postconditions, and assertions.
    Together with the protection of user requirements, this states the intended
    authority policy. R1.3 remains consistent and closed.

    The earlier request for an enforcement mechanism was too detailed for this
    overview. This does not establish that the policy is enforced: preservation
    of executable meaning and user obligations after agent edits remains in
    R1.11, with ownership protection in R1.8. Regeneration before edits alone
    is not that guarantee; protected parts must survive the accepted edits.
    The previously listed regeneration/merge and comparison alternatives remain
    possible designs, not author-selected mechanisms. Whether additional
    preconditions can exclude failing inputs remains in R1.9.

    *What the remaining scope question means:* the verifier reasons about the
    translated Cangjie source, not the machine code emitted by the ordinary
    Cangjie compiler. A compiler bug could turn a correctly verified source
    function into an executable that violates its contract. This does not
    require verifying the compiler or adding another implementation task.
    It only requires stating the limit of the claim.

    Suggested scope statement, not yet an author decision: verification
    establishes the user requirements for the Cangjie source revision supplied
    to the pipeline, under the stated semantic and external-contract
    assumptions. Applying that result to the compiled executable additionally
    assumes that the compiler and runtime preserve those semantics.
    A source-level-only claim is also sufficient if explicitly scoped as such.
    Dependency binding remains in R1.5; “satisfiable solution” versus successful
    verification remains in R1.13.
  ]
  #answer[]
]
