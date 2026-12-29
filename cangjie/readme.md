# Cangjie development environment

On Linux, enter the shared development shell from the repository root:

```sh
nix develop
```

The shell sets `CANGJIE_HOME` to the packaged SDK (`cjc` and `cjpm`, without `stdx`) alongside Viper.
The SDK lacks C++ headers, so the prototype uses `../Cangjie/cangjie_compiler/output` relative to the repository root.
For another compiler build, run `make -C prototype CANGJIE_HOME=/path/to/compiler/output`.

`prototype/stdlib/std` is the project copy of the Cangjie runtime's `stdlib/libs/std`.
`make -C prototype stdlib` builds the packages the examples use (`core`, `math` and
`collection`) from those sources. The SDK still supplies the compiler, runtime and native FFI.

Proof annotations are built into the prototype; no macro import is needed.
`make -C prototype verify INPUT=examples/bubble-sort.cj` checks the sorting client
against `ArrayList`'s declared contracts, not the library implementation.

`make -C prototype verify INPUT=examples/generic-bubble-sort.cj` checks
`bubbleSort<T>` once for symbolic `T`. The `Comparable<T>` contracts assume
`compare` and the relational operators agree with one heap-independent
`order` observation. The caller must establish that `>` is asymmetric and
that “not greater than” is transitive. All pairs in index order satisfy `<=`;
each adjacent `compare` returns `Ordering.LT` or `Ordering.EQ`. The proof
counts distinct values separately even when they tie in the ordering.
Native runs exercise concrete types; they do not prove comparator conformance.

For a single `where T <: B<T>` bound from `std.core`, executable binary
operators and one-argument methods use the selected member's `@Requires`
and `@Ensures` clauses. In assertions, they need a heap-independent definition of the form
`@Ensures[result = expression]`. Its preconditions still apply. The expression
may call the interface's declared `@Pure` observations. Logical `=` always
compares values; `==` and `!=` each need their own operator contract.

`List<T>` declares a ghost state type `Q`. `ArrayList<T>` uses `Seq<T>`
internally, but the client sees only `ArrayList<T>.Q` and the pure observation
`ArrayList<T>.contents(q)`. Equal contents need not mean equal witnesses.
`a.state(q)` owns the list fields and relates the observed sequence to the
live prefix of the backing `Array`. Only `RawArray` has a ghost storage field.

Pass the current witness to a read with `@CallProof[given q = current](a[i])`.
A write returns a new witness: `@CallProof[given q = current; bind r as next](a[i] = v)`.
Use `next` for subsequent operations, or save it in a mutable ghost local
with `@Proof(current = next)` before leaving the branch.

Use `make -C prototype erase INPUT=examples/bubble-sort.cj` for native client source.
The standalone research trials use `erase-annotations` for execution only, not verification.

```sh
cjc --version
cjpm --version
```
