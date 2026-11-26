#let history(options, answer, followup) = [
  *What is preserved by the first translation, including after LLM edits?*
  “Almost as is” does not state a correctness obligation. Specify how the
  executable meaning and user obligations of Cangjie relate to FormalCangjie,
  and why adding proof constructs cannot change executable behavior. Explain
  what is regenerated or invalidated when source changes so that verification
  cannot silently refer to a stale body or an obligation attached to the wrong
  declaration. This is a translation contract, not a request for implementation.
  #followup[
    *Closed at design level.*
    The revised translation paragraph requires preserving the original code
    and its behavior. With the earlier sections this answers the issue:
    translation correctness is trusted and not formally proved; structural
    edits protect executable code and user/translator contracts (R1.8/R1.9);
    source changes trigger regeneration and reproving. The reviewer had
    treated these existing commitments as missing.

    Not settled here: exact Cangjie-to-FormalCangjie transformation rules are
    the next design work; Viper encoding is R1.12; reuse of verification
    results is R1.13. Ghost erasure alone does not protect contracts: weakening
    a postcondition changes no runtime behavior.
    Background research (Prusti, Gobra, Nagini ghost checks, Why3 erasure,
    Why3/Boogie proof reuse) is on the
    #link("http://thesis.pc.l/research-r1-11.html")[R1.11 research page].
  ]
]
