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

    *Which heap locations may the invariant read?* Excluding public fields
    does not restrict reads to the receiver. Two instances of the same class
    can share a child; mutating the child's private field through a method
    can invalidate a parent's assertion without writing a parent field.
    Either restrict reads (including through predicates) to the receiver's
    private fields and by-value components, or require explicit permissions
    protecting every mutable dependency. Adding the declared assertion to a
    contract is compatible with R2.3; inventing missing `acc` is not. What
    supplies read permission for a declaration such as `this.lo <= this.hi`?
    The caller must establish the resulting contract, including at interface
    calls; an implementation cannot silently strengthen its interface.

    The #link("http://thesis.pc.l/research-r1-12.html#class-invariants")[comparison and checked callback example]
    illustrate these alternatives. The independent `for` question remains:
    what can the invariant refer to before the first iteration and on exit,
    when there is no current element?
  ]
  #answer[]
]
