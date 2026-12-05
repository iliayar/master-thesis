#let history(options, answer, followup) = [
  *Where must loop and class invariants hold?*
  + *Loops:* a `while` invariant holds at the condition test, initially and
    after each iteration. For `for (i in 0..n)`, what does `i` denote there,
    including at exit? Specify a source notion such as the next range value,
    rather than requiring users to name a desugared iterator.
  + *Classes:* when must constructors, public and private methods establish,
    preserve or restore the invariant? Outside writes to a public field,
    mutation through an alias, or a callback while the invariant is broken
    can invalidate an entry assumption. See #link("https://www.jot.fm/issues/issue_2004_06/article2/")[Barnett et al.];
    Viper has no built-in class invariants (encoding: R1.12).
  #options[
    + Restrict dependencies to non-public primitive/value fields of `this`;
      check constructor and public-method exit, assume at public entry, and
      reject reentrant calls while broken.
    + Use a predicate that methods explicitly open and restore; agent-supplied
      `unfold`/`fold` permits more programs at the cost of more annotations.
  ]
  #followup[
    *Class invariants resolved.* A constructor establishes the first folded
    instance on normal return. A public instance method receives it through
    its precondition, unfolds it on entry and restores it for its postcondition.
    A callback, even through an alias, must meet the same public precondition.
    The invariant need not hold after each assignment.

    Requiring a folded instance at every private call was not selected.
    A private helper passed just `acc(this.f)` uses that permission directly:
    it neither assumes the invariant nor automatically unfolds it a second time.
    Clients may pass the opaque predicate but cannot open it; this boundary
    applies equally to human and agent proofs. Interface implementations
    cannot strengthen interface preconditions.

    Public fields are excluded from invariants, not from the language; getters
    and setters are not required. The receiver-only restriction was not
    selected. The invariant may package permissions reached through a private
    reference, subject to those visibility rules. For example, to
    read `this.child.n`, it needs read access to both the `child` slot and
    `n` on that child. `acc(this.child)` alone supplies only the first.
    R2.3 rules out adding the second implicitly. Opacity hides those
    resources from clients; folding checks that they are available. Returning
    the child reference alone does not give the caller permission to write `n`.

    The #link("http://thesis.pc.l/research-r1-12.html#class-invariants")[comparison and checked callback example]
    illustrate these alternatives.

    *Loop placement accepted.* The `while` example puts `@Invariant` first
    in the body. Which of these proof rules does that placement denote?
    #options[
      + *Body entry:* prove the assertion on first entry and re-establish it
        on each path to the next entry. A `for` element is bound there.
        An empty loop never reaches this point; after the last iteration,
        reason from the exit path, not by assuming the assertion still holds.
      + *Loop head:* the first line merely attaches the annotation. Prove it
        before the first guard test and again before each subsequent test.
        It then holds on normal guard-false exit, even for an empty loop.
        A `for` invariant under this rule must not rely on a current element
        at exhaustion; restrict it to in-scope state or define a cursor.
    ]
    For example, `x > 0` holds on every body entry to `while (x > 0)` even
    if the final iteration sets `x = 0`. It is not a loop-head invariant in
    that case. State the chosen rule for both `while` and `for`; the lowering
    mechanism is not needed here.
  ]
  #answer[]
]
