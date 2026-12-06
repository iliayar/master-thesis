== Iterator and Iterable: who may advance the cursor? <iterator-contract>

#let src = "https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/iterator.cj"

#link(src + "#L14")[`Iterable<E>`] promises `iterator(): Iterator<E>`, not a fresh cursor or a replay of a previous traversal. Give each producer a contract for acquiring the cursor and for any backing storage it borrows. The abstract `Iterator<T>` has a public empty `init()`; a concrete subclass must establish its own initial state. Its inherited `iterator()` returns *this*, preserving the state and permission already held. Thus `for (x in it)` consumes `it`, not a copy. There is no public iterator operator overload in this file.

=== The protocol to verify

`Cursor(this,q)` owns the right to advance this cursor. `Step(q,r,q1)` describes one poll; `done(q)` is a pure observation of the ghost state. Each implementation defines them once. The last two clauses below are *interface requirements*, not choices left to implementations.

```text
@Predicate func Cursor(i: Iterator<T>, q: State)
@Given[q: State]
@Requires[Cursor(this, q)]
@Ensures[exists q1 :: Cursor(this, q1) && Step(q, result, q1)
                    && (result == None ==> done(q1))
                    && (done(q) ==> result == None)]
func next(): Option<T>
```

The first `None` establishes `done` in the returned cursor. On the next valid call, `done` forces `None`, which reestablishes `done`. Induction covers any number of later calls on the *same* cursor, including through an alias. Any operation that returns that cursor's resource must preserve an already established `done`; `iterator()` on the cursor returns it unchanged. No runtime flag or frozen concrete state is required.

For a finite snapshot take `done(S,k) = (k == |S|)`. A generator that always returns `Some` can take `done(q) = false`: it must then prove it never returns `None`. A trace `None, Some(x)` fails conformance regardless of the model chosen. The law says nothing about whether exhaustion is ever reached. #link("https://doc.creusot.rs/src/creusot_std/std/iter.rs.html#36-51")[Creusot’s `IteratorSpec`] likewise separates steps from completion; the two implications above specify our persistence requirement.

*Scope.* These postconditions constrain each normally returning call; termination of a poll or traversal requires a separate progress proof. Exhaustion forbids a later value, not other specified effects. Each call needs the cursor's resources and validity conditions (e.g. no invalidating a borrowed collection). Callbacks may update their declared footprint but must preserve the cursor protocol through aliases. Exceptional exits and concurrent advancement are not specified here.

#link("/research-classified-cursor.html")[Worked example: a stronger interface with a terminating poll and an executable finiteness query, implemented by a generator and a forwarding wrapper. Includes the commented Viper translation.]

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

  The empty base constructor claims no elements; the concrete constructor establishes `remaining`. Calling `iterator()` on an existing cursor returns the same object and transfers the same permission. From `remaining([a,b])`, one alias gets `Some(a)`; the next call through either alias gets `Some(b)`. Only the finite snapshot contract promises these particular elements. Every verified implementation must preserve exhaustion once observed.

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
- #link(src + "#L260")[`flatMap(f)`] polls the current inner cursor first. After an absent or exhausted inner, it polls the outer; `Some(x)` installs `f(x).iterator()` and retries, while outer `None` returns `None`. At that return the outer is exhausted and the retained inner, if any, is also exhausted. Later polls may still call both, but neither can yield a value if both implement the interface law. The wrapper must establish this from their contracts, not assume its own postcondition.
- #link(src + "#L406")[`intersperse(s)`] polls and caches the first `Option` *at construction*. Its first `next()` returns the cache without polling; in the alternate phase it polls into the cache and returns `Some(s)` only if that poll succeeded, otherwise `None`. It then returns the cache on the next call. Hence no trailing separator on a finite source, but even `it.intersperse(s).take(0)` already polled `it` once. An output sequence alone would miss this effect.
