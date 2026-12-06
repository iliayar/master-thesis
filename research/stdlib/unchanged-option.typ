== Option: keep both exits and the callback

#link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/option.cj")[`std/core/option.cj`], `getOrThrow()` (lines 15–24). Insert only the two contract lines above its existing `@Frozen` declaration:

```cj
@Ensures[this == Some(result)]
@Raises[NoneValueException: this == None]
@Frozen
public func getOrThrow(): T {
    match (this) {
        case Some(v) => v
        case None => throw NoneValueException()
    }
}
```

No precondition. `Some(x)` cannot take the declared exceptional exit; `None` cannot return normally. There is no axiom for `getOrThrow`: the two arms establish the obligations by the enum's constructor rules. Equality here is logical payload identity/value, not a call to `T.==`. The `Some` arm transfers no permission to fields of a returned reference. `@Raises` below and above is proposed syntax: each modeled throw must match a listed type and satisfy its condition in the exceptional poststate; the normal postcondition applies only on return. This is partial correctness, not a promise that an arbitrary callback terminates or allocation succeeds.

`map<R>` (lines 61–66) calls `transform(v)` on presence, never on absence. To make call count observable, specialize the proposed higher-order contract to a callback which counts calls. Let `Count(k)` own `acc(counter.n)` with value `k`; `F` is a pure ghost model of its result. `Calls` below specifies the contract of an actual invocation, not an instruction to call the callback again. This instance allows no modeled exceptional exit from the callback.

```cj
@Given[k: Int, F: T -> R]
@Requires[Count(k) && (this == None || k < Int64.Max)]
@Calls[transform(x): {Count(k) && k < Int64.Max} -> {Count(k+1) && result == F(x)}]
@Ensures[match (this) {
    case None => result == None && Count(k)
    case Some(x) => result == Some(F(x)) && Count(k+1)
}]
public func map<R>(transform: (T) -> R): Option<R>
```

This is one client instance, not a restriction on library callbacks: the reusable rule takes any checked callback precondition and normal/exceptional outcomes. On `Some(x)` pass the actual argument and resources once and wrap only a normal result; a callback exception propagates with its poststate. On `None` no invocation precondition is needed and the resources are unchanged. `getOrThrow(exception)` has a distinct exceptional rule: on `None`, if the factory returns `e`, throw *that same object*; if the factory itself throws, propagate that exit. Neither case occurs on `Some`.

*Rest of the declaration.* `getOrDefault`, `filter`, `flatMap`, `ifSome` and `ifNone` use the same conditional-call rule; `isSome`, `isNone` and `flatten` need only tags and payloads. The unchanged `filter` also needs typed lowering of `?? return None` and the implicit lift `v` to `Some(v)`. The constrained extensions for equality, hashing and formatting must resolve and check the actual operation on `T`; they are not pure by virtue of their names. The #link("#option")[class contract] lists the outcomes by member. There is no explicit intrinsic in this file to justify trusting the whole type.
