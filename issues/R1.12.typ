#let history(options, answer, followup) = [
  *Which semantic differences must the Viper encoding account for?*
  Viper's mathematical integers do not automatically model bounded Cangjie
  integer operations. For example, proving that increment increases a value
  requires accounting for the source type's boundary behavior. State the
  relationship between source executions and Viper executions, including
  numeric operations, struct updates, control flow, and failures admitted by
  R1.6. Which obligations establish this relationship, and which parts remain
  trusted? Unsupported semantics should not be justified by textual similarity.
  #followup[
    *Current assessment — concrete encoding rules remain open.*
    Settled elsewhere and not reopened here: both translations are trusted and
    not formally proved (R1.4); signed/unsigned 32/64-bit integers, now with
    default throwing (prove overflow absent) and explicit wrapping (permit wraparound) per R1.6;
    operation-safety proofs and no executable termination checks (R1.10);
    contract protection (R1.8/R1.9); run acceptance (R1.13).

    Remaining: describe how the admitted subset is represented in Viper.
    “Almost as is” does not say this; for example, Viper `Int` addition does
    not wrap at the Cangjie type's boundary. The rules must cover:
    + throwing operations checked for in-range results versus typed wrapping
      results; conversions follow the source policy too. Cover each admitted
      operation's failure conditions, not just addition: division/remainder
      need distinct rules (zero divisor, signed `MIN / -1`);
    + the effective overflow policy used by verification must match compilation.
      The #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/Appendix/compile_options.md")[compiler's
      `--int-overflow` option] can select throwing, wrapping, or saturating.
      Either fix the supported build default to throwing or carry the actual
      policy into verification, rejecting unsupported policies. This asks for
      the semantic agreement, not a build-system implementation;
    + distinguish bounded source values from the mathematical arithmetic now
      selected by default in R2.3; respect the DSL's admitted quantifier domains;
    + structs and enums as values whose class-typed fields stay references:
      copying a struct does not copy the objects it refers to;
    + class members: every Viper object has every declared field and methods
      are top-level, so source member checks must happen before lowering;
    + generated heap access that does not exclude aliases the source admits:
      full permission to both `x.f` and `y.f` implies `x != y`;
    + interface implementations checked against the interface contract.
    This asks for concrete rules and their explanation, not a translator proof.

    Research for the author's class question: Viper domain axioms are global
    assumptions and cannot observe heap updates, so they cannot replace a
    checked class interface. Separate class verification works through method
    contracts plus an exported abstract predicate, with checked implementation
    obligations. Evidence, including a local Silicon run, is on the
    #link("http://thesis.pc.l/research-r1-12.html")[R1.12 research page].

    Moved out of this issue: which proof constructs FormalCangjie exposes
    (lemmas, ghost state, quantifier proofs) is a language-design question for
    the ghost-code note, not an encoding rule. It is on the
    #link("http://thesis.pc.l/research-proof-constructs.html")[proof constructs page],
    with the author's target recorded there: support general proofs in the
    chosen logic, not a minimum for selected examples.
  ]
  #answer[]
]
