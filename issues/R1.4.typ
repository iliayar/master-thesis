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
    *Updated assessment — two remaining points.*
    The revision now explicitly trusts the translation to IVL and consistently
    places authoritative user requirements in Cangjie, translated into
    FormalCangjie. Restricting edits to verification-related parts resolves
    the earlier ambiguity about the intended authority over executable code.
    R1.3 remains consistent and closed. The answer confirms regeneration;
    there is no need to justify why translation is rerun.

    + *Preservation after agent edits.* Regeneration before the repair loop
      establishes the starting program, not necessarily the final candidate.
      The pipeline currently translates, lets the agent edit FormalCangjie,
      then verifies that edited file. What guarantees that the accepted
      candidate still has the regenerated executable code and user obligations?
      One design-level invariant is enough: only permitted proof annotations
      can be merged into regenerated code, or protected parts are checked
      against that translation before acceptance. No storage format or
      implementation algorithm is requested. Restrictions on generated
      contracts themselves remain in R1.9.
    + *Scope of the guarantee.* Tie success to the current Cangjie source
      revision and its user requirements under the stated semantic assumptions.
      Clarify whether this is a source-level claim only, or also a claim about
      the executed artifact conditional on compiler/runtime correctness.
      External contract assumptions must remain outside agent authority;
      dependency-version binding stays in R1.5.

    The new pipeline's “satisfiable solution” criterion is assessed separately
    in R1.13, which already tracks verification acceptance.
  ]
  #answer[]
]
