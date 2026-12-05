= Cangjie verification with LLM agents

Compared with `plan.typ`: *Change* replaces a stated rule; *Add* supplies a missing rule or section. Unmarked text retains the current design. The marks are proposals, not changes to the review status.

== Abstract

The developer writes the requirements; the agent supplies the proof. After a source edit, repair the changed proof and keep caller proofs whose assumptions still hold. Whether this reduces maintenance work is the evaluation question.

== Overview

+ Translate typed Cangjie and its contracts to FormalCangjie.
+ Let the agent edit the permitted proof constructs. Translate the result to Viper; return failed obligations to the agent.
+ *Change — acceptance.* Require successful verification of every required body and obligation for the current source, not a satisfying assignment. A timeout, unsupported body or missing obligation is not a proof.

The guarantee is partial correctness: from a permitted entry state, modeled operations are safe and a normal return satisfies the postcondition. It depends on both translations, the verifier and the declared assumptions. Executable termination is not implied.

*Trial — a missing body.* `advance(c, limit)` promises `c.n >= limit` but writes `c.n = 0`. Keeping the declaration and dropping the body lets Viper prove the caller against the promise. Checking the concrete body rejects it. A green result for the caller is therefore not a green result for the package.

== Cangjie subset

- Keep sequential packages, `Bool`, signed and unsigned 32/64-bit integers, structs, enums, classes, functions, branches and loops. Default arithmetic requires proof that overflow cannot occur; `@OverflowWrapping` preserves wraparound. Division requires a nonzero divisor in either mode.
- *Change — inheritance.* Instead of direct interface implementation only, also admit an abstract base class with inherited concrete methods and implementations of abstract methods. Calls through the base type use its contract. General inheritance and default interface implementations remain outside the subset.
- *Add — generic code and function values.* Check generic bodies using only the operations promised by their type bounds. Admit named functions, bound methods and closures as values; a function type alone gives no contract for effects.

  *Example — one generic body, two requirements.* `first<T>(x, y)` can return `x` for every `T`. `smaller<T>(x, y)` cannot choose the lesser value unless the caller supplies an ordering or `T` has an ordering bound. Checking both only at `T = Int64` would hide the missing requirement. Check the body against its declared bounds or the supplied comparator's contract.

- *Add — arrays.* Model indexed reads, writes, slices and bulk copies used by verified code. Check bounds and permissions; preserve aliasing when two views share storage. A trusted native primitive needs an explicit contract.

  *Trial — a copy within bounds.* Growing a deque changed `[20, 30, 40]` into `[0, 0, 20]`. Size stayed three and every access was in bounds: the source and destination offsets were reversed. Specify what `copyTo` writes *and what it leaves unchanged*. Then `reserve` must establish the same logical sequence it received. The original failed that check; swapping the offsets passed.

- *Change — throwing branches.* Keep exception handling out of scope. Admit a `throw` in an otherwise supported body only if the precondition makes it unreachable. For example, extracting a present option is admissible; extracting an arbitrary option is not.

== Intermediate Cangjie dialect

Keep three owners: user requirements, translator obligations, agent proof steps. The first two are not editable by the agent. The agent may add assertions, loop invariants and contracts for non-public helpers without user contracts. Every caller, including another helper, must establish the callee's precondition.

*Change — permitted edits.* Also allow the agent to declare checked `@Lemma`s, call them in proof code and introduce erased local witnesses. No proof step may add an axiom, grant a permission or alter an executable result. User-defined assumptions remain user-owned.

*Example — a reusable proof step.* Two methods traverse a list in pieces and need `reverse(a ++ b) == reverse(b) ++ reverse(a)`. Prove the identity once by induction on `a`; both methods can call the lemma without adding executable code. An axiom would skip the induction entirely.

*Trial — why require the proof to terminate?* Two lemmas each promise `false` and call each other on the same input. Neither reaches a return. Partial correctness alone accepts the cycle, but an erased call would give its caller `false` immediately. Checking a decreasing measure across both calls rejects it.

== FormalCangjie <language-trial>

Keep `@Requires`, `@Ensures`, `@Assert`, `old`, `result` and explicit `acc` permissions. Assertion arithmetic is mathematical. A loop invariant holds on each actual entry to the body, not automatically on exit. Constructors establish the opaque class invariant; public instance methods open it on entry and restore it on return.

- *Add — ghost state.* Use the existing `@Predicate` with erased parameters, locals and finite sequences to relate owned storage to a logical value. Opening and closing a predicate must conserve its permissions. Predicate bodies may be recursive; proof computations must terminate and cannot write executable state.

  ```cj
  @Given[xs: Seq<T>]
  @Requires[items(xs)]
  @Ensures[items(reverse(xs))]
  func reverseInPlace(): Unit
  ```

  *Example — a no-op reversal.* Leaving `[a, b]` untouched preserves size, membership and every permission. None of those facts distinguishes the no-op from a reversal. With distinct `a` and `b`, the sequence postcondition requires `[b, a]` and rejects `[a, b]`. `xs` is a proof value; the implementation need not copy the list.

- *Add — callback contracts.* State the required and returned permissions, result and change to captured or global state. Check the actual function against this contract when it is supplied. Establish the precondition at *each* call. Keeping a closure does not duplicate its permissions; it must retain the resources it needs or receive them when called. Restore any invariant the callback may use before invoking it.

  *Trial — right values, wrong effects.* Filtering inputs 0 through 4 with a counting predicate yielded 1 and 3 in both builds. A second call per candidate changed the final count from 5 to 10. The result sequence alone accepts either build. Relate the change in the captured counter to the number of candidates examined; only the original satisfies that contract.

- *Add — abstract state in method contracts.* A base type may name an opaque `@Predicate` in a method contract. Each concrete class supplies its representation and proves its methods meet that contract. A factory can bind ghost parameters of the base contract to state which behavior its result guarantees. A caller uses that guarantee, not a stronger contract hidden in an override. Copying a reference does not copy permissions.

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

*Example — wrong overload.* Only `put(x)` promises to store a single value unchanged. If its annotation is attached to `put(x, transform)` by name alone, a caller could claim the stored value is `x` without checking the transform. Both overloads still compile after macro erasure. Bind the annotation to the resolved declaration, not the name `put`.

== Translation from FormalCangjie to Viper

- *Change — value and heap semantics.* Replace “almost as is” with explicit rules: copy struct and enum values; preserve identities of referenced objects. Lower field reads and writes with their permissions. Check bounded arithmetic or compute its wrapped result according to the source operation, not the assertion arithmetic.

  *Example — copying a struct with a reference field.* After `b = a`, assigning `b.tag = 1` does not change `a.tag`; writing `b.cell.n = 1` changes the cell observed through `a.cell`. Treating the whole struct as a reference gets the first case wrong; deep copying it gets the second wrong. Copy the fields, including the reference value, but not the referenced object or its write permission.

  *Trial — a guard that can throw.* Converting `2147483648` to `Int32` in a loop guard wraps to `Int32.Min` under wrapping arithmetic but throws under checked arithmetic. Using mathematical integers for the executable cast misses both outcomes. Translate the cast under its source policy, then check the body invariant only if the guard actually enters the body.

- *Add — indirect calls.* Preserve evaluation order, receiver and captured environment. Verify every possible implementation against the declared contract: no stronger precondition, no extra permissions required, no weaker result or effect guarantee. This includes inherited bodies. An unchecked target must be rejected or explicitly trusted, never silently accepted.

  *Example — an invalid override.* `Sink.put(x)` accepts zero. A subclass whose `put` requires `x > 0` can verify its own body but cannot implement that contract: a caller may pass zero through `Sink`. Check the override against the base declaration when admitting the subclass, not against the inputs in one client test.

- *Change — library assumptions.* Do not assume every usable release is verified. Record which version and contract a caller used and whether the contract was verified or explicitly trusted. In both cases the caller must establish the precondition. Proof distribution remains out of scope.

  *Example — a native copy.* A caller relies on `copyTo` leaving the destination prefix untouched. If a replacement library promises only that the copied range is correct, the old caller proof no longer follows, even though the signature is identical. Record the exact trusted contract and recheck the dependency; proving the caller does not verify the native copy.

== Proof maintenance <pipeline-replay>

*Add — reuse rule.* Recheck a changed body. Keep an unchanged caller's proof only if its assumptions still hold: the new contract accepts all previously permitted calls and preserves all previously promised results, heap effects and permissions. Include callback contracts, dispatch conformance and trusted dependencies. If compatibility cannot be proved, recheck affected callers. Retaining an old hint is not retaining a proof.

*Trial — which edit needs caller work?* A caller passes a counter at zero and needs `n >= limit` on return. Replacing an increment loop by `n = limit` strengthens the result to equality. The new body and a call under the old contract both verify. A second edit requires a strictly positive entry counter. Its body still verifies, but checking the old call now fails at zero. Contract compatibility distinguishes these cases; a changed-file rule cannot.

== Evaluation

*Add — comparison.* Repair the same edits with and without access to the previous contract. Fix the current user requirements, tools and repair budget. Record verified repairs, human interventions, caller proofs rechecked, cost and failures. Reject incorrect edits; weakening a requirement or adding trust does not count as repair.

*Add — library-independence check.* Verify a user-defined iterator through its base type using only library contracts and ordinary method dispatch. Adding the implementation must not require a verifier change. For a `for` loop, preserve Cangjie's calls, their order and the stopping condition; do not assume the traversal is finite, pure or repeatable.

*Evidence boundary.* The trials above use native Cangjie runs or hand-written Viper models, not a general frontend. The filter model enumerates its concrete targets; it does not establish library independence. Replay the missing-body, lemma and repair controls with `experiments/sanity/replay.py`, and the collection trials with `experiments/stdlib/{filter,deque}/replay.py`. #link("http://thesis.pc.l/research-stdlib.html")[Class contracts and research].
