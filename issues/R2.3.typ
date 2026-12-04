#let history(options, answer, followup) = [
  *What is the contract language, and who writes permissions?*
  The `statement` DSL is still TODO; these points need answers when it is
  written:
  + *Assertions, not statements.* Viper statements are commands, including
    `inhale`, `exhale`, and `assume`, which R1.3 excludes. Contracts and
    invariants are Viper *assertions*.
  + *Cangjie semantics.* Names (`this.f`, parameters) are Cangjie names, and
    arithmetic is the source arithmetic. In `@Ensures[ result == x + 1 ]` on
    `Int64`, `+` wraps at the type's boundary (R1.4/R1.6); Viper's `+` does
    not. Choose whether contract arithmetic is source (wrapping) or
    mathematical, with an explicit conversion for the other.
  + *Primitives.* Postconditions need the returned value and entry-state
    values (`old`); collection properties need quantifiers over source types.
  + *Permissions.* Viper assertions include `acc(x.f)`; the prototype
    (`cangjie/test.cj`) uses it in user contracts. The Abstract targets users
    unfamiliar with verification, and a permission requirement can narrow
    a contract: full access to both `x.f` and `y.f` implies `x != y`.
  #options[
    + User contracts are side-effect-free Cangjie expressions plus `result`,
      `old`, and quantifiers, without permissions. The translator generates
      footprints that preserve aliases; the agent may add permission
      annotations only where it may add contracts.
    + One Viper-like assertion language including `acc`, used by users and the
      agent alike.
  ]
  #followup[
    *Partially resolved.* The revised DSL uses expressions, not Viper commands.
    Cangjie field names, `result` and `old` are explicit, and contract integers
    use mathematical arithmetic by default. This is separate from R1.6:
    in a wrapping function, `result == x + 1` is false at `Int64.Max`, as
    intended for that mathematical postcondition. Can the author specify the
    wrapped result by an ordinary formula, or is there an explicit wrapping
    operation? A dedicated operator is not required.

    *Permissions resolved.* A read of `x.f` must be justified by an available
    read permission. If none is available, `@Requires[x.f > 0]` is not
    well-defined; the verifier must not insert `acc(x.f)` to make it pass.
    No `acc` is needed at every read when permission is already available.
    An explicit permission precondition is a caller obligation, not a way to
    create permission. R1.9's limits on agent-added preconditions still apply.

    *Predicate assertions versus lemma calls.* The intended restriction is
    to predicates and lemmas rather than arbitrary executable methods. The
    DSL bullet still says “and method”; if that means receiver syntax for
    those proof declarations only, say so. A Viper-style predicate can name
    a resource assertion: for example, `owns(x)` can stand for a folded
    predicate whose body contains `acc(x.f)`. Using it requires the predicate
    permission; unfolding exposes its body, it does not invent permission.
    Is this the intended meaning of the new `@Predicate` form?

    A lemma with `requires P` and `ensures Q` is different: calling it is a
    proof step that must establish `P` before it may use `Q`, not a Boolean
    term inside `@Ensures[...]`. Which forms may appear in an assertion, and
    where does a proof-only call go instead? R2.7 tracks the call rule; this
    issue needs only the boundary of the expression language.

    Other expressions must also be well-defined (e.g. nonzero divisors).
    Are quantifiers supported, and if so does an `Int64` binder range over
    `Int64` values or all mathematical integers? These affect what can be
    proved; an exhaustive builtin list or implementation design is not needed.
  ]
  #answer[]
]
