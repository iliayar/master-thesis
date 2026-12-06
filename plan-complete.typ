= Cangjie verification with LLM agents

Compared with `plan.typ`: *Change* replaces a stated rule; *Add* supplies a missing rule or section. Unmarked text retains the current design. The marks are proposals, not changes to the review status.

Each proposal compares the current subset or proof rule (*Without*) with a concrete encoding (*With*). “Cannot” means without rewriting the source, inspecting a hidden implementation or assuming the property to be proved. Several proposals add no expressive power: for those, the example identifies a missing check or a maintenance cost instead. Contract fragments are proposed FormalCangjie; `P ⊢ Q` is a verifier obligation, not a source annotation.

== Abstract

The developer writes the requirements; the agent supplies the proof. After a source edit, repair the changed proof and keep caller proofs whose assumptions still hold. Whether this reduces maintenance work is the evaluation question.

== Overview

+ Translate typed Cangjie and its contracts to FormalCangjie.
+ Let the agent edit the permitted proof constructs. Translate the result to Viper; return failed obligations to the agent.
+ *Change — acceptance.* Require successful verification of every required body and obligation for the current source, not a satisfying assignment. A timeout, unsupported body or missing obligation is not a proof.

The guarantee is exception-free partial correctness: from a permitted entry state, no modeled exception is raised (even if it would be caught), and every normal return satisfies the postcondition. This does not imply termination. Allocation is assumed to succeed; fatal runtime failures are outside the model.

The long-term target is the standard-library data structures *as shipped*: add specifications and proof annotations, not replacement implementations. Preserve each executable declaration, branch, callback and intrinsic call. A separately reviewed bug fix changes the source baseline; restricting the input to hide the bug does not. Specifying an API, proving its Cangjie wrappers, and trusting its runtime primitives are three different results.

*Without:* a file containing only the declaration of `advance(c, limit)` can verify its caller; that verdict cannot distinguish a verified body from an omitted one. *With:* require `for every required source obligation o: emitted(o) && proved(o)`. In the trial, `@Ensures[c.n >= limit]` produced the obligation `0 >= limit` on the path that wrote `c.n = 0`. It fails for `limit = 1`; omitting the path instead fails the coverage check.

== Cangjie subset

- Keep sequential packages, `Bool`, signed and unsigned 32/64-bit integers, structs, enums, classes, functions, branches and loops. Default arithmetic requires proof that overflow cannot occur; `@OverflowWrapping` preserves wraparound. Division requires a nonzero divisor in either mode.
- *Change — inheritance.* Instead of direct interface implementation only, also admit an abstract base class with inherited concrete methods and implementations of abstract methods. Calls through the base type use its contract. General inheritance and default interface implementations remain outside the subset.

  *Without:* direct interface implementation cannot represent the unchanged declaration `class B <: A` where `A` is an abstract class with a concrete `read()` that calls abstract `value()`. *With:* translate `A.read(this)` once; its call to `this.value()` uses `A.value`'s contract. For `B.value() = 7`, a base postcondition `result >= 0` gives the obligation `7 >= 0`. Copying `read` into every class is an alternative lowering, not a reason to require the user to rewrite `A`.

- *Add — generic code and function values.* Check generic bodies using only the operations promised by their type bounds. Admit named functions, bound methods and closures as values; a function type alone gives no contract for effects.

  *Without generic types:* the proof of `first(x: Int64, y: Int64)` says nothing about `first` on references. *With:* check `first<T>(x: T, y: T): T { x }` against `@Ensures[result == x]` for an arbitrary `T`, using logical equality, not a user-defined `==`. For a closed program one could instead verify every concrete instantiation; that is not one reusable library proof.

  *Without function values:* a direct call to `counter.accepts(x)` is representable, but `apply(f, x) { f(x) }` has no single named callee; two `Counter` objects can supply the same method with different receivers. *With:* represent the bound value as `(Counter.accepts, counter)` and lower application to `Counter.accepts(counter, x)`. A lambda similarly carries its captured environment. The callback contract below specifies which such values `apply` may accept.

- *Add — arrays.* Model indexed reads, writes, slices and bulk copies used by verified code. Check bounds and permissions; preserve aliasing when two views share storage. A trusted native primitive needs an explicit contract.

  *Without:* bounds and `newSize == oldSize` admit both `[20, 30, 40]` and `[0, 0, 20]` after growth. *With:* for distinct source and destination arrays with valid ranges, let `S, D` be their entry contents. Specify `D' = D[..d] ++ S[s..s+n] ++ D[d+n..]`; require read permission on the source range and write permission on the destination range. A slice is a view: for `v = a[1..3]`, `v[0] = x` updates `a[1]`, not a fresh array. The deque trial rejected the reversed copy offsets against `@Requires[items(xs)] @Ensures[items(xs)]`; the corrected offsets verified.

- *Change — throwing branches.* *Without:* forbidding `throw` rejects the original `getOrThrow()` body even on `Some(7)`; deleting the throwing branch would also accept the unsafe call on `None`. *With:* keep its `match`, require `this == Some(x)`, and emit `this == Some(x) && this == None ⊢ false` at the throw. The returning arm must prove `result == x`. This verifies the normal call without adding exception handling.

  The public precondition declares the intended safe inputs. At each explicit `throw`, the entry facts and path condition must imply `false`; at each potentially failing operation or call, they must imply its safety precondition. Only *after* a call may its postcondition be used. The rule applies to callbacks and dynamic targets when invoked. A handler, `unsafe` block or agent-added assumption cannot discharge the obligation. No exceptional postcondition is needed in this profile.

== Intermediate Cangjie dialect

Keep three owners: user requirements, translator obligations, agent proof steps. The first two are not editable by the agent. The agent may add assertions, loop invariants and contracts for non-public helpers without user contracts. Every caller, including another helper, must establish the callee's precondition.

For `x / y`, the translator emits `@Assert(y != 0)` in addition to the applicable arithmetic checks. The agent may prove it from a branch guard or put `@Requires[y != 0]` on an eligible private helper. That moves the obligation to every call; it does not discharge it. Neither erasing the assertion nor excluding zero from a protected user contract is an allowed repair.

*Change — permitted edits.* Also allow the agent to declare checked `@Lemma`s, call them in proof code and introduce erased local witnesses. No proof step may add an axiom, grant a permission or alter an executable result. User-defined assumptions remain user-owned.

*Without the edit permission:* `n >= 0 ⇒ (n*(n+1)) mod 2 == 0` is already expressible over mathematical integers. The user can declare a lemma; the agent cannot introduce one reusable proof for two callers. *With:* permit an agent-owned lemma with `@Requires[n >= 0]`, `@Ensures[(n*(n+1)) mod 2 == 0]` and `@Decreases[n]`. At zero the product is zero; otherwise call the lemma on `n-1` and use `n*(n+1) = (n-1)*n + 2*n`. Both callers invoke the proved lemma. This changes proof ownership, not mathematical expressiveness.

*Without the termination check:* lemmas `L(n)` and `R(n)` can each promise `false` by calling the other without returning; erasing the calls would make `false` available to a caller that does return. *With:* the trial used measures `2*n+1` and `2*n` on `n >= 0`. The edge `R(n) → L(n)` requires `2*n+1 < 2*n`, so the circular proof is rejected.

== FormalCangjie <language-trial>

Keep `@Requires`, `@Ensures`, `@Assert`, `old`, `result` and explicit `acc` permissions. Assertion arithmetic is mathematical. A loop invariant holds on each actual entry to the body, not automatically on exit. Constructors establish the opaque class invariant; public instance methods open it on entry and restore it on return.

For a checked `Int32` increment, `@Requires[acc(c.n) && c.n < Int32.Max]` permits the write; `@Ensures[acc(c.n) && c.n == old(c.n) + 1]` excludes a no-op. Permission alone admits the no-op; the equality alone grants no permission. In `while (c.n < limit)`, `@Invariant(c.n < limit)` is asserted on body entry, not after exit. For private fields `lo, hi`, an opaque `@Invariant[acc(lo) && acc(hi) && lo <= hi]` lets a constructor establish ordering without giving callers permission to invalidate it.

- *Add — ghost state.* Use the existing `@Predicate` with erased parameters, locals and finite sequences to relate owned storage to a logical value. Opening and closing a predicate must conserve its permissions. Predicate bodies may be recursive; proof computations must terminate and cannot write executable state.

  ```cj
  @Given[xs: Seq<T>]
  @Requires[items(xs)]
  @Ensures[items(reverse(xs))]
  func reverseInPlace(): Unit
  ```

  *Without an ordered model:* `owns(list) && size == 2` cannot distinguish `[a,b]` from `[b,a]` for distinct `a,b`. *With:* define `items(node,xs)` recursively: an empty chain represents `[]`; a nonempty one owns the value and link fields and satisfies `exists tail :: xs == [node.value] ++ tail && items(node.next,tail)`. Opening the predicate exposes those field permissions; closing it returns them. The public `items(xs)` hides the head.

  *Is a sequence primitive necessary?* No. Given a checked read-only `at(i)`, the same reversal is `size == old(size) && forall i: Int :: 0 <= i < size ==> at(i) == old(at(size-1-i))`. Both encodings need permission to observe the elements. The missing information in an ownership-only contract is *order*, not sequence syntax.

  *Without a local witness:* `old(c.n)` names method entry, not the count after `prepare()` has run. *With:* bind an erased local `k = c.n` just after `prepare()` and use `@Invariant(c.n == k + processed)` during the next phase. An explicit snapshot label could replace the local. Neither requires an executable copy.

- *Add — callback contracts.* State the required and returned permissions, result and change to captured or global state. Check the actual function against this contract when it is supplied. Establish the precondition at *each* call. Keeping a closure does not duplicate its permissions; it must retain the resources it needs or receive them when called. Restore any invariant the callback may use before invoking it.

  *Without an effect contract:* `(T) -> Bool` admits a callback that leaves its counter alone and one that increments it. A result-only filter specification also admits calling the latter twice. *With:* for a counting callback use `{counter(k) && k < Int64.Max} f(x) {counter(k+1) && result == keep(x)}`, with `keep` a fixed pure test. After `m` consumed candidates require `counter(k+m)`. The filter trial returned 1 and 3 in both builds, but consuming five candidates left counts 5 and 10; the second violates the contract.

  Storing `f` does not duplicate `counter(k)`: put it in the returned object's predicate or require it at demand time. If the callback may re-enter its receiver, the call must also supply that receiver's invariant. Neither fact follows from `f`'s function type.

- *Add — abstract state in method contracts.* A base type may name an opaque `@Predicate` in a method contract. Each concrete class supplies its representation and proves its methods meet that contract. A factory can bind ghost parameters of the base contract to state which behavior its result guarantees. A caller uses that guarantee, not a stronger contract hidden in an override. Copying a reference does not copy permissions.

  *Without abstract state:* a base postcondition `result is Some or None` allows two calls to return the same first item. Referring to `array.pos` instead does not type-check for a linked implementation. *With:* both implementations supply `remaining(xs)` below. For an array it owns the position and a stable readable suffix `xs`; for a chain it owns a cursor into nodes with values `xs`. A factory returns `result.remaining([a,b])`. The client can prove the second result is `Some(b)` even through an alias, without naming either representation. This uses ordinary predicates and dispatch, not an iterator primitive.

  *Example — `Option<T>`.* `Some(T)` and `None` are enum constructors; neither needs a contract. Annotate the operations that inspect them. For the standard `getOrThrow()` body:

  ```cj
  @Given[x: T]
  @Requires[this == Some(x)]
  @Ensures[result == x]
  public func getOrThrow(): T
  ```

  Matching `Some(v)` binds `v` to the stored value; `None` cannot satisfy the precondition. Here `==` is logical value equality, not a call to `T`'s equality operator. Returning a reference gives no new permission to its fields.

  *Example — full `Iterable<E>` interface.* The SDK interface has one executable method: `iterator()`. `next()` belongs to the abstract class it returns. Here is a user-written contract for a finite snapshot. `xs` is a ghost sequence, not a copy made at runtime.

  ```cj
  public interface Iterable<E> {
      @Predicate
      func ready(xs: Seq<E>)

      @Given[xs: Seq<E>]
      @Requires[ready(xs)]
      @Ensures[result.remaining(xs)]
      func iterator(): Iterator<E>
  }
  ```

  `ready(xs)` owns what this implementation needs to supply a cursor over `xs`. The caller exchanges it for `remaining(xs)` on the result; the interface promises neither a fresh cursor nor a second traversal.

  ```cj
  public abstract class Iterator<T> <: Iterable<T> {
      @Predicate
      func remaining(xs: Seq<T>)

      @Predicate
      func ready(xs: Seq<T>) { remaining(xs) }

      @Given[xs: Seq<T>]
      @Requires[remaining(xs)]
      @Ensures[if (xs.size == 0) {
          result == None && remaining(xs)
      } else {
          result == Some(xs[0]) && remaining(xs[1..xs.size])
      }]
      public func next(): Option<T>

      @Frozen
      public init() {}

      @Given[xs: Seq<T>]
      @Requires[ready(xs)]
      @Ensures[refEq(result, this) && result.remaining(xs)]
      @Frozen
      public func iterator(): Iterator<T> { this }
  }
  ```

  The empty base constructor claims no elements; the concrete constructor establishes `remaining`. Calling `iterator()` on an existing cursor returns the same object and transfers the same permission. From `remaining([a, b])`, one alias gets `Some(a)`; the next call through either alias gets `Some(b)`. Only callers that establish the snapshot precondition can use this guarantee. A non-snapshot contract can instead relate the old state, result and new state without promising permanent exhaustion on `None`.

== Translation from Cangjie to FormalCangjie

Preserve executable behavior, types and ownership of annotations. *Add — attachment check.* Resolve each annotation to its declaration or loop and type-check it before erasure. A no-op macro can test executable behavior; compiling it does not verify its contract.

*Without:* recording `owner = "put"` cannot distinguish `put(x)` from `put(x, transform)`. Both annotations erase to the same executable program even if `@Ensures[stored(x)]` was attached to the wrong overload. *With:* record `(resolved declaration ID, typed postcondition)` before erasure; lower `stored(x)` only for `put(x)`. Reject an unbound name or lost annotation. The formula already exists; what was missing was its subject.

== Translation from FormalCangjie to Viper

- *Change — value and heap semantics.* Replace “almost as is” with explicit rules: copy struct and enum values; preserve identities of referenced objects. Lower field reads and writes with their permissions. Check bounded arithmetic or compute its wrapped result according to the source operation, not the assertion arithmetic.

  *Without:* treating a struct as a reference makes `b.tag = 1` change `a.tag` after `b = a`; deep-copying the struct's referenced cell makes `b.cell.n = 1` invisible through `a.cell`. Neither models both observations. *With:* encode `b := Pair(a.tag, a.cell)`, then `b := Pair(1, b.cell)`. With `acc(a.cell.n)` and `b.cell == a.cell`, the write `b.cell.n := 1` establishes `a.cell.n == 1` and leaves `a.tag` unchanged. The two references name one permission, not two.

  *Without machine arithmetic:* translating an `Int32` cast as the identity on mathematical integers cannot distinguish wrapping from failure at `x = 2147483648`. *With:* for a checked cast emit `Int32.Min <= x && x <= Int32.Max`; for a wrapping cast encode `((x + 2^31) mod 2^32) - 2^31`, with nonnegative remainder. The former obligation fails; the latter yields `Int32.Min`. In the loop-guard trial only the wrapping execution entered the body.

- *Add — indirect calls.* Preserve evaluation order, receiver and captured environment. Verify every possible implementation against the declared contract: no stronger precondition, no extra permissions required, no weaker result or effect guarantee. This includes inherited bodies. An unchecked target must be rejected or explicitly trusted, never silently accepted.

  *Without:* verifying `PositiveSink.put` under `x > 0` says nothing about a call `sink.put(0)` made through `Sink`, whose contract accepts `x >= 0`. *With:* check `{Pre_base} call override {Post_base}`, including permissions the base promised back. The entry obligation `x >= 0 ⊢ x > 0` fails at zero. Callers need only the base contract once this check passes for every admitted target.

  Evaluation order matters independently of dispatch. If `f` increments a counter and `g` reads it, `(f(), g())` cannot be lowered to two independent result constraints. For left-to-right evaluation, encode `a := call f(); b := call g(); result := (a,b)`; `g` receives the state returned by `f`.

- *Change — library assumptions.* Do not assume every usable release is verified. Record which version and contract a caller used and whether the contract was verified or explicitly trusted. In both cases the caller must establish the precondition. Proof distribution remains out of scope.

  *Without provenance:* the same `@Ensures[dst[0] == old(dst[0])]` can be a checked guarantee or an assumption about a native copy into `dst[1..]`. The formula cannot tell the caller which. *With:* record `(library version, contract, verified | user-trusted)` with the caller proof. If a replacement contract only constrains the copied range, `Post_new ⊢ dst[0] == old(dst[0])` fails: keep neither the old assumption nor the old verdict silently.

=== Worked rule: byte lookup followed by extraction

*Public contract.* Let `Bytes(s,B,q)` mean that `s` has byte sequence `B` under a read share `q`. For any `i: Int64`, `s.get(i)` returns the same resource and `if 0 <= i < |B| then Some(B[i]) else None`. No index precondition and no UTF-8 boundary test: `s.size` counts bytes. This is a contract to derive from the #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/string.cj#L123-L131")[unchanged body], not an axiom about `get`.

+ *Backing storage.* Opening `Bytes` reveals `(myData,start,length) = (a,o,n)`, `n = |B|`, and `0 <= o <= o+n <= capacity(a)` in mathematical integers. For each `0 <= j < n`, it supplies `acc(slot(a,o+j),q)` with `0 < q <= 1` and initialized byte `B[j]`. An empty window needs no slots. Construction must establish this predicate; copying the descriptor does not copy its permissions.
+ *Branch condition.* Under `@OverflowWrapping`, `UInt64(i)` denotes `i mod 2^64` with nonnegative remainder. `UInt64(n)` is exactly `n` because the stored length is `UInt32`. A negative `Int64` therefore compares at least `2^63`, greater than every possible `n`; a nonnegative one keeps its value. Thus the original `>=` guard selects exactly `i < 0 || i >= n`. That branch returns `None` without reading a slot.
+ *Primitive call.* On the other branch, `0 <= i < n`. Widening the `UInt32` start to `Int64` is exact; `o+i < 2^33`, so the executable addition cannot wrap here. The storage predicate gives both `0 <= o+i < capacity(a)` and permission to that slot. The versioned contract of `arrayGetUnchecked` requires a live backing, an in-bounds initialized slot and positive read permission; it returns that slot's value without throwing, writing or consuming the permission. Hence the read is `B[i]`; the source's implicit lift to `Option<Byte>` returns `Some(B[i])`. Refold the same `Bytes` on return.
+ *Caller obligation.* `getOrThrow()` requires `Some(x)` and returns `x`. The postcondition of `get` supplies it under `0 <= i < s.size`; composition then yields `B[i]`. Without that fact, extraction is not justified: even `i < s.size` alone admits `i = -1`. The lookup itself remains legal. No caller needs to unfold `Bytes` or reason about the unsigned comparison.

== Proof maintenance <pipeline-replay>

*Add — reuse rule.* Recheck a changed body. Keep an unchanged caller's proof only if its assumptions still hold: the new contract accepts all previously permitted calls and preserves all previously promised results, heap effects and permissions. Include callback contracts, dispatch conformance and trusted dependencies. If compatibility cannot be proved, recheck affected callers. Retaining an old hint is not retaining a proof.

*Without:* checking the new body or comparing signatures cannot decide whether a caller proved under the old contract remains valid. *With:* verify a bridge `{Pre_old} call new {Post_old}` and the changed body separately. In the trial, with the same input and permissions, `n == limit ⊢ n >= limit` succeeds. Strengthening the entry condition instead gives `0 <= n <= limit ⊢ n > 0`, which fails at zero. Recheck affected callers if the bridge fails. Rechecking all callers is sound too; the bridge is a reuse rule, not a new assertion primitive.

== Evaluation

*Add — comparison.* *Without:* one repaired `advance` body cannot establish “access to the old contract reduces human repair work.” Both runs might have succeeded without it. *With:* pair two runs per edit: `A = repair(edit, oldContract)`, `B = repair(edit, noOldContract)`. Fix requirements, tools and budget. Compare verified success, human interventions, caller proofs rechecked and cost. A changed requirement, new trust or accepted incorrect edit is not a successful repair. This is a measurement, not a FormalCangjie postcondition.

*Add — library-independence check.* *Without:* a dispatch encoding listing only `RangeSource` and `FilterIterator` cannot check an unchanged base-typed client with a new `One<T>` implementation. *With:* let `One(a)` establish `remaining([a])` and prove its override against the same `next()` declaration above. The client must derive `{remaining([a])} next() {result == Some(a) && remaining([])}` without adding a verifier rule. A `for` loop obtains the iterator once and polls until the first `None` or an early exit; no general finiteness or purity axiom is needed. This is a proposed acceptance test, not a result of the two-target trial.

*Evidence boundary.* The trials above use native Cangjie runs or hand-written Viper models, not a general frontend. The filter model enumerates its concrete targets; it does not establish library independence. Replay the missing-body, lemma and repair controls with `experiments/sanity/replay.py`, and the collection trials with `experiments/stdlib/{filter,deque}/replay.py`. #link("http://thesis.pc.l/research-stdlib.html")[Class contracts and research].

*Unchanged-library acceptance.* For a pinned build, enumerate members (including extensions), reachable bodies and primitive dependencies. Count a member as body-verified only when its original typed operations and call targets survive annotation erasure, its public contract covers the intended exception-free domain, and every safety and normal-return obligation is proved. A narrower domain is not a successful repair. Publish unresolved members and versioned assumptions separately. #link("http://thesis.pc.l/research-stdlib.html#unchanged")[Annotation-only examples and the alternative of specifying exceptional exits].
