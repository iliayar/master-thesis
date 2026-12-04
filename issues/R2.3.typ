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

    *Explicit permissions accepted.* The DSL now exposes Viper's `acc`; it
    no longer promises permission-free field access. `acc(x.f)` in a
    precondition requires the caller to supply permission; it does not mint
    permission. R1.9 already limits where the agent may add a precondition.
    What happens to `@Requires[x.f > 0]` if no other assertion supplies read
    access? Either reject it as not well-defined, or specify an implicit
    permission requirement visible to callers. An inferred requirement for
    two reads must not silently rule out `x == y` (R1.12).

    *Method access is now explicit; which calls denote values in contracts?*
    Permission to read `x.f` does not make `x.bump()` a logical expression:
    it might modify `x` or never return. Excluding method calls for now is
    sufficient. If some are admitted, require a pure, terminating specification
    meaning and check the call's preconditions, including heap access.

    Other expressions must also be well-defined (e.g. nonzero divisors).
    Are quantifiers supported, and if so does an `Int64` binder range over
    `Int64` values or all mathematical integers? These affect what can be
    proved; an exhaustive builtin list or implementation design is not needed.
  ]
  #answer[]
]
