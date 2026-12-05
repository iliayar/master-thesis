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

    *Opacity accepted for clients.* Clients can hold and pass the invariant
    without inspecting its body. Does “opaque to user” mean that only proofs
    inside the declaring class can open it and must prove it again to close
    it? The boundary should apply to client proof code regardless of whether
    the author or the agent wrote it. Public and interface contracts expose
    the predicate, not its expansion; implementations must not strengthen
    interface preconditions.

    *Opacity does not grant permissions.* Holding `acc(this.child)` protects
    the reference slot, not `this.child.n`. Returning the reference neither
    transfers permission to `n` nor prevents writes by an alias that already
    has it. Are invariant reads limited to private receiver fields and their
    by-value components, or may they follow references when the invariant
    explicitly carries permission for each mutable location read? In either
    case a read needs permission under R2.3. Adding the declared invariant
    to a method contract must not silently add missing `acc` to its body.

    The #link("http://thesis.pc.l/research-r1-12.html#class-invariants")[comparison and checked callback example]
    illustrate these alternatives. The independent `for` question remains:
    what can the invariant refer to before the first iteration and on exit,
    when there is no current element?
  ]
  #answer[]
]
