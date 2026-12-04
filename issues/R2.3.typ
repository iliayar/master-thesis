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
    *Updated after the executable overflow-policy revision.*
    The wrapping-only premise above describes the earlier subset, not the
    newly admitted default throwing behavior. No contract arithmetic choice
    has yet been made: a Viper-based DSL need not inherit the function's
    executable overflow policy.

    Specify whether contract arithmetic is mathematical by default, uses
    bounded source operations, or provides an explicit choice between them.
    For a wrapping implementation of `x + 1`, mathematical
    `result == x + 1` fails at the maximum input, whereas a contract expressing
    the wrapped result can hold. For a throwing implementation, proving
    absence at the code operation does not define the meaning of arbitrary
    arithmetic elsewhere in assertions.

    If throwing arithmetic is allowed in assertions, its definedness must
    itself be checked; an overflowing assertion must not silently evaluate
    to true or discard the obligation. The existing permission, naming,
    `result`, `old`, and quantifier questions remain open.
  ]
  #answer[]
]
