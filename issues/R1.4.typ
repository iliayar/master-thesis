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
    Accepted: the guarantee is conditional on a trusted base — the
    Cangjie-to-FormalCangjie translation, FormalCangjie constructions and
    predefined axioms, and Viper. User-marked requirements are authoritative;
    the agent edits only what verification needs. This agrees with R1.3.

    Remaining gaps:
    + *Missing trusted component.* Viper checks the encoding of FormalCangjie,
      not FormalCangjie itself; that encoding emits `inhale`, axioms, and
      permissions, so it is trusted too.
    + *Executable code is not explicitly protected.* “Everything except
      requirements set by user” includes translated executable statements and
      translator obligations. State which constructs the agent may add.
    + *Enforcement.* The boundary must not rely on agent cooperation, e.g.:
      #options[
        + Regenerate executable code and user requirements from current Cangjie
          on every run and combine them with a separate agent-editable proof
          layer; reject entries that do not attach to the generated program.
        + Let the agent edit the whole FormalCangjie file, then erase the
          agent-editable constructs and require the rest to equal a fresh
          translation of the current source.
      ]
    + *Claim scope.* Which source revision, under which semantics; whether the
      compiler and runtime are trusted; dependency contracts as assumptions.
    + *Location of user requirements.* Cangjie comments, or FormalCangjie
      “written by hand”? State which is authoritative.
  ]
  #answer[In my world the regeneration of FormalCangjie is an absolutely obvious thing.]
  #followup[
    *Closed.*
    Accepted: both translations, FormalCangjie, and Viper are trusted; their
    formal proofs are out of scope. Applying the result at runtime assumes
    compiler correctness (sidenote). Requirements originate in Cangjie, and
    FormalCangjie is regenerated from source (author's answer). Agent edits are
    assertions, loop invariants, and pre/postconditions on non-public functions
    without user contracts.

    Not selected: the two enforcement alternatives above remain possible
    designs; an enforcement mechanism is too detailed for this overview.

    Arithmetic: reopened when the subset gave source integers unbounded,
    no-overflow semantics, which even a correct compiler would not preserve.
    Previously resolved by wrapping arithmetic on signed/unsigned 32/64-bit
    integers with mandatory `@OverflowWrapping`; the author rejected mandatory
    range-safety proofs as too strong. The latest source supersedes that choice
    with throwing/wrapping semantics and overflow-absence proofs. This is not
    unbounded executable arithmetic: throwing behavior can be preserved by
    proving overflow unreachable. The trusted-base boundary remains closed;
    R1.6 now limits overflow-absence proofs to default throwing operations.
    Effective policy and concrete encodings remain obligations in R1.12.

    Tracked elsewhere: preservation after edits (R1.11), ownership (R1.8),
    generated contracts (R1.9), library binding (R1.5), Viper encoding
    (R1.12), run acceptance (R1.13).
  ]
]
