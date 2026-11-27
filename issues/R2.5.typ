#let history(options, answer, followup) = [
  *Where must loop and class invariants hold?*
  + *Loop invariants on `for`.* A `while` invariant holds before the loop and
    after each iteration, where the condition is evaluated. In
    `for (i in 0..n)`, `i` does not exist at that point; after desugaring into
    a `while` over a counter or iterator, the invariant would refer to a
    generated variable. Define the invariant on the source loop, e.g. over the
    next value of `i`, so that `i == n` holds on exit.
  + *Class invariants.* State when an invariant is checked (after the
    constructor? at public method exit?), where it is assumed (public method
    entry?), and whether private methods may break it. Restrict what it may
    depend on:
    - a public mutable field can be changed from outside the class without
      any method running;
    - an invariant reading another object's field breaks when that object is
      updated through an alias, without the owning object being involved;
    - a callback during a method can observe the object while the invariant is
      broken.
    Without such restrictions, assuming the invariant on method entry is
    unsound; see Barnett et al.,
    #link("https://www.jot.fm/issues/issue_2004_06/article2/")[Verification of
    object-oriented programs with invariants] (JOT, 2004). Viper has no class
    invariants; the encoding is R1.12's.
  #options[
    + Invariants may mention only non-public fields of `this` holding
      primitive or value types; checked at constructor exit and public-method
      exit, assumed at public-method entry; calls that may reach the same
      object while it is broken are rejected.
    + Encode the invariant as a predicate that methods explicitly open and
      restore (Viper `unfold`/`fold`), with the agent supplying these steps.
      Handles more programs, at the cost of more proof annotations.
  ]
  #answer[]
]
