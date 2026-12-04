#let history(options, answer, followup) = [
  *Which semantic differences must the Viper encoding account for?*
  Which rules connect source executions to Viper for arithmetic, value
  updates, control flow and failures? Mathematical increment always increases;
  wrapping increment does not. Textual similarity is not an encoding rule.
  #followup[
    *Open: describe the encoding, not a formal translator proof.* Trust and
    edit authority are settled (R1.4, R1.8/R1.9), as are operation safety,
    unchecked executable termination (R1.10) and the scope of R1.13.
    + Model signed/unsigned 32/64-bit operations and conversions under R1.6:
      check range for throwing, compute the wrapped value for wrapping.
      Distinguish division from remainder at zero and at signed `MIN / -1`.
      Constrain the build default or read the effective
      #link("https://gitcode.com/Cangjie/cangjie_docs/blob/main/docs/dev-guide/source_en/Appendix/compile_options.md")[`--int-overflow` policy];
      reject unsupported policies. Source values are bounded, unlike R2.3's
      mathematical assertion arithmetic and integer quantifiers.
    + Structs and enums are values; copying a class-valued field preserves
      the reference. Check member validity before lowering: Viper fields are
      global and methods top-level. Do not silently rule out `x == y` through
      full permissions on both `x.f` and `y.f`.
    + Check implementations against interface contracts. For separate class
      verification, method contracts and an exported abstract predicate can
      hide representation; global domain axioms cannot observe heap updates.
      See the #link("http://thesis.pc.l/research-r1-12.html")[class encoding research and Silicon example].

    Proof constructs (lemmas, ghost state, quantifier proofs) are a language
    decision, not a lowering rule. The #link("http://thesis.pc.l/research-proof-constructs.html")[proof-constructs research]
    records the author's goal: general proofs in the chosen logic, not just
    proofs for selected examples.
  ]
  #answer[]
]
