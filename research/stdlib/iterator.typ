== Iterator and Iterable: who may advance the cursor? <iterator-contract>

#let src = "https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/iterator.cj"

#link(src + "#L14")[`Iterable<E>`] promises `iterator(): Iterator<E>`, not a fresh cursor or a replay of a previous traversal. Give each producer a contract for acquiring the cursor and for any backing storage it borrows. The abstract `Iterator<T>` has a public empty `init()`; a concrete subclass must establish its own initial state. Its inherited `iterator()` returns *this*, preserving the state and permission already held. Thus `for (x in it)` consumes `it`, not a copy. There is no public iterator operator overload in this file.

=== The protocol to verify

Use an opaque predicate per implementation and a logical step relation. Here `q` is an entry state, not necessarily an index; `r` is an `Option<T>`. The predicate owns the right to advance the cursor and the permissions its implementation needs. The relation describes one actual poll, including the `None` case:

```text
@Predicate func Cursor(i: Iterator<T>, q: State)
@Requires[Cursor(this, q)]
@Ensures[exists q1 :: Cursor(this, q1) && Step(q, result, q1)]
func next(): Option<T>
```

A finite sequence-backed producer can refine `q` to `(S,k)`, where `S` is the entry sequence: yield `Some(S[k])` and increment `k` if `k < |S|`; at `k == |S|` return `None` with the same state. The latter is a *refinement*: abstract `next()` need not preserve state on `None`, stay exhausted forever, or reach `None` at all. For a loop proof, compose successive `Some` steps into a yielded prefix and account separately for the final poll or early exit. #link("https://doc.creusot.rs/src/creusot_std/std/iter.rs.html#36-51")[Creusot’s `IteratorSpec`] takes this approach: `produces(old, visited, tail)` has empty-prefix and concatenation laws, while `completed` is separate. Cangjie additionally needs an explicit permission because copying an object reference does not copy its cursor state.

*Normal-return assumptions.* For every poll and callback actually reached, supply its precondition and normal termination; a scan also needs a finite path to its specified stop. Use the producer’s validity rule (e.g. no invalidating a borrowed collection), not a universal snapshot rule. Callback contracts thread their own effect state: each call may update its declared footprint, must preserve the cursor and unrelated permissions, and may not advance an alias behind the caller’s back. This applies to overloaded comparisons too. Assume representable `Int64` increments for `count` and `enumerate`. Exceptional exits, concurrent advancement and cursor invalidation are not specified here.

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

=== Terminals: the result and the residual cursor

For the #link(src + "#L431")[bounded extensions] and #link(src + "#L535")[general terminals], each successful poll consumes that item; a *drain* consumes through and including the first `None` poll. Return the resulting cursor permission to the caller. No extra poll follows a decisive item.

- `first()` is one `next()`; `isEmpty()` makes exactly the same poll but returns whether it was `None`. On `[a,b]`, `isEmpty()` returns `false` and the next `first()` returns `Some(b)`. `at(n)` with `n < 0` returns `None` without polling; otherwise return the zero-based `n`th item (consuming it and its predecessors), or `None` at the first failed poll.
- `any(p)` / `none(p)` stop at the first true result and return `true` / `false`; on `None` return `false` / `true`. `all(p)` stops at the first false result, else returns `true` at `None`. Call `p` once per consumed item, in order. `contains(e)` is `any` with `item == e` (`T <: Equatable<T>`); it need not inspect the suffix.
- `count()` drains and returns the number of items; `last()` drains and returns the last `Some`, or `None` if empty. `forEach(f)` drains and returns `Unit` after calling `f` once per item. `fold(z,f)` drains by left-associating `f(acc,item)` starting at `z`; `reduce(f)` seeds from the first item, returning `None` on empty, otherwise `Some(acc)`. A singleton `reduce` makes no callback.
- `max()` / `min()` drain, returning `None` on empty. Seed with the first item; replace only when `item > best` / `item < best` (`T <: Comparable<T>`). This specifies the actual comparisons, even for effectful operators. Under a lawful, stable total order it gives the first of tied extrema.

=== Adapters: concrete transitions behind the public return type

Each #link(src + "#L473")[factory] returns a new wrapper around the *existing* cursor(s). Move their advancement permission into its predicate; polling the wrapper unfolds it, executes the following steps and folds the updated states back in. Owning the wrapper is not a second permission to poll the original independently. The independent-input rule for binary adapters needs disjoint cursor footprints; where inputs alias, model a single shared state and thread both polls through it. The constructors below do not poll or call the supplied function, *except* for `intersperse`’s first poll.

- #link(src + "#L37")[`filter(p)`, `map(f)`], #link(src + "#L365")[`filterMap(f)`, `inspect(f)`]: `map` polls once and transforms a `Some`; `inspect` instead performs the action and returns that same item. Both pass through `None` without a callback. `filter` / `filterMap` keep polling until the predicate accepts / the transform yields `Some(y)`, or an upstream `None` ends *this* poll. Rejected items and their callback effects are consumed. Infinitely many rejections need not yield an answer.
- #link(src + "#L336")[`enumerate()`] polls once, pairs each success with a zero-based `Int64` index and advances the index only on success. A `None` does not reset the index.
- #link(src + "#L100")[`step(k)`, `skip(k)`, `take(k)`]: normal construction requires `k > 0` for `step`, `k >= 0` for the others (else `IllegalArgumentException`). `step` yields the first success, then skips `k-1` successes before each yield; a `None` returns immediately without resetting the gap. `skip` pays its outstanding debt in successful polls, returning `None` immediately if interrupted; once paid it forwards the next poll. `take` spends one unit *before* each forwarded poll, even a `None`; at budget zero it returns `None` without touching the source. Thus `skip(0)` forwards, `take(0)` never polls, `step(1)` forwards.
- #link(src + "#L217")[`concat(other)`] forwards the left cursor until its first `None`, permanently switches sides, and polls the right cursor *in that same call*. #link(src + "#L306")[`zip(other)`] instead evaluates `(left.next(), right.next())` before matching: two polls on normal return, even if one yields `None`; a lone success is lost. No end flag suppresses later polls. The #link("https://gitcode.com/Cangjie/cangjie_compiler/blob/e63751cc0def9e2ac12382ef445bfe20c0b78baa/src/CHIR/AST2CHIR/TranslateASTNode/TranslateTupleLit.cpp#L12")[tuple lowering] visits children left to right: `it.zip(it)` on `[a,b,c]` gives `Some((a,b))`, then consumes `c` and returns `None`, not pairs of equal items.
- #link(src + "#L260")[`flatMap(f)`] obtains the outer iterator on construction, without polling it. On demand poll the current inner cursor first, if any. On absent inner or inner `None`, poll the outer: `Some(x)` installs `f(x).iterator()` and retries; outer `None` returns `None`. One wrapper poll may thus call `f` repeatedly for empty inners. The public `f` returns an `Iterator`; its contract must supply permission to advance that result, not just its element type. The implementation *retains* the last inner when the outer returns `None`, so a later poll tries that inner again; do not model an unconditional permanent end.
- #link(src + "#L406")[`intersperse(s)`] polls and caches the first `Option` *at construction*. Its first `next()` returns the cache without polling; in the alternate phase it polls into the cache and returns `Some(s)` only if that poll succeeded, otherwise `None`. It then returns the cache on the next call. Hence no trailing separator on a finite source, but even `it.intersperse(s).take(0)` already polled `it` once. An output sequence alone would miss this effect.
