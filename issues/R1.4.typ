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
    *Closed again after choosing source-level wrapping overflow.*
    Both translations are explicitly trusted; authoritative requirements
    originate in Cangjie; regeneration is confirmed by the author; and agent
    edits are limited to allowed verification segments: invariants, additional
    pre/postconditions, and assertions, excluding user-owned requirements.
    The compiler-correctness sidenote resolved the earlier scope question
    without requiring compiler verification. The later arithmetic and user-axiom
    revisions reopened this issue and R1.3; their overview conflicts are now
    resolved by the explicit wrapping and experimental trust policies.

    The earlier request for an enforcement mechanism was too detailed for this
    overview. The earlier closure accepted the stated authority policy, not
    evidence of its implementation. Preservation of executable meaning and user obligations
    after edits remains in R1.11, with ownership protection in R1.8.
    Regeneration before edits alone is not that guarantee; protected parts must
    survive the accepted edits. The earlier regeneration/merge and comparison
    alternatives remain possible designs, not author-selected mechanisms.

    Generated contracts must not silently narrow the user's claim (R1.9).
    Dependency assumptions and artifact binding remain in R1.5, translation
    semantics in R1.11/R1.12, and successful verification rather than a
    “satisfiable solution” in R1.13. The earlier overview closure did not
    discharge any of those obligations.

    Reopening was necessary when the subset assigned unbounded, no-overflow
    semantics to source integers: even a correct compiler would preserve
    bounded behavior rather than that model. The author has now chosen
    wrapping arithmetic and requires `@OverflowWrapping` on source functions
    performing arithmetic. The revised prose agrees, so verification must
    model wrapping rather than erase overflow. Overflow freedom is not a
    mandatory guarantee, and the prior recommendation to require range-safety
    proofs was not selected.

    The subset now selects signed and unsigned 64-bit and 32-bit source
    integers. Faithful encoding of their wrapping operations remains in R1.12.
    Mandatory source annotations are part of the admitted subset, not an
    agent permission to change the program's arithmetic policy. The earlier
    merge/comparison alternatives were not selected requirements. R1.8/R1.11
    now settle the protection and preservation policies at the design level;
    concrete Viper encoding rules remain in R1.12 and run acceptance in R1.13.
  ]
]
