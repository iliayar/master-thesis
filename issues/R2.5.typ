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
    *Accepted:* constructors establish the invariant on normal return; public
    instance methods require and preserve it. It need not hold after each
    assignment. A private helper has no automatic invariant assumption; a
    callback into a public method, even through an alias, must meet its
    precondition. Public fields are excluded from the invariant, not from
    the language. This rule does not require getters or setters.

    *Who may open it is settled; when they can do so is not.* Clients may
    pass the opaque predicate but cannot unfold it. The declaring class may
    unfold it in implementation proofs, whether human- or agent-written.
    Public and interface contracts expose the predicate, not its expansion;
    implementations must not strengthen interface preconditions.

    “In the beginning of each class method” includes a private helper whose
    caller has already unfolded the invariant and passed just `acc(this.f)`.
    There is no folded instance to unfold again. Should entry unfolding apply
    only when the method receives the predicate? Recommended: such a helper
    uses its field permission directly; a method receiving the predicate can
    unfold it and must fold it again before a call or return that requires it.
    Alternatively, require the folded predicate even at private calls; then
    helpers cannot be called while it is broken. Neither policy gives a fresh
    constructor an invariant to unfold: it establishes the first instance.

    *Deep permissions accepted.* The receiver-only restriction was not
    selected. The invariant may package permissions reached through a private
    reference, subject to the field visibility rules above. For example, to
    read `this.child.n`, it needs read access to both the `child` slot and
    `n` on that child. `acc(this.child)` alone supplies only the first.
    R2.3 rules out adding the second implicitly. Opacity hides those
    resources from clients; folding checks that they are available. Returning
    the child reference alone does not give the caller permission to write `n`.

    The #link("http://thesis.pc.l/research-r1-12.html#class-invariants")[comparison and checked callback example]
    illustrate these alternatives. The independent `for` question remains:
    what can the invariant refer to before the first iteration and on exit,
    when there is no current element?
  ]
  #answer[]
]
