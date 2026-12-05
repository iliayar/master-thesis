== Design decision <call-contract>

*A function value carries a checked contract; an iterator carries the right to advance one particular cursor.* Neither needs a new kind of executable object. Use `@Predicate` to describe the resources and logical state and ghost arguments to name them. What is new is a rule for *calling* an unknown function and a rule for *transferring* a cursor. A predicate saying that a contract holds is not itself proof that an arbitrary closure implements it.

=== Function values: check the implementation once, the precondition at each call

A function type `(A) -> B` tells us what it accepts and returns, not what it reads, writes or guarantees. Give a higher-order parameter a named call contract. For each legal input it states required permissions, a precondition, returned permissions, and a relation between the old state, result and new state. This applies equally to a named function, bound method or lambda. The captured receiver or variables belong to this particular function value; the code alone does not identify its state.

```text
Call(f, a, b, x, r)   // allowed transition: old state a, argument x, result r, new state b
Env(f, a)             // resource for f's captures; not a claim that f implements Call
{ Env(f,a) * argument resources; Pre(a,x) }
  r = f(x)
{ Env(f,b) * promised resources; Call(f,a,b,x,r) }
```

`*` means the resources can be held together; it does not assert that all references are distinct. At binding, check that the actual body meets the required contract (or that its already checked contract implies it): no stronger entry requirements, no weaker guarantees, no extra write permission. At invocation, the calling library must establish the precondition and transfer the required resources, even on a later or repeated call. Copying a function value does not copy permissions to captured objects. A lazy adapter may retain the closure; it must retain the right to call it, or explicitly require that right on each demand. Do not silently restore a retained resource to the client at construction or upon abandonment. Check captured aliases, arguments and globals under the same rule.

Two useful instances of the *same* rule:

- *Stable query.* The body has no observable writes, reads only its declared footprint and returns the result of a fixed logical relation on its argument and stable inputs. A filter may promise the exact subsequence satisfying that relation. A read-only closure over a mutable threshold is not a fixed mathematical predicate if somebody may change the threshold between calls. Stabilize the footprint or state the relation per call.
- *Stateful action.* Thread a ghost state through the *actual* calls; do not invoke the callback again in the postcondition. A counting predicate can update a separate counter while it selects elements. In an eager filter the counter advances during construction of the result; with a lazy filter it advances only when candidates are tested. The filter must preserve the traversed collection's required resources throughout. A callback allowed to remove its current list node does not satisfy this contract.

The agent may supply loop invariants and checked lemmas connecting calls. It may not assert a closure is pure, invent its footprint or assume a history law. Executable callbacks retain the ordinary partial-correctness guarantee. Claim that an operation returns only with separate progress evidence; a function invoked *in the logic* must instead be demonstrably total and effect-free. Restrict throwing paths by caller obligations or document them separately, not by erasing the throw.

=== Iterators: specify one call before specifying a traversal

Let `Cursor(it,k)` package the right to advance `it` from logical state `k`. `next()` consumes that state and returns a successor state plus `Some(x)` or `None`. Each concrete cursor supplies its own transition relation and requirements on the underlying source. Two names for the same cursor see one position, not independent traversals. Constructors that actually allocate independent positions may promise that separately. A list cursor can reborrow list permissions at each call; a cursor over stable text can share a read permission. Invalidated cursors do not satisfy the normal-step contract.

For a stable finite source one can choose `k` to be the remaining sequence. For a stateful or potentially infinite source use a transition and summarize any *finite* observed prefix. A filter step consists of zero or more rejected input steps followed by an accepted step or a source `None`, with the callback relation applied in that order. On infinite rejected input it need not return. Do not turn one `None` into a promise of permanent exhaustion unless the implementation proves it. A `for` loop stops at the first `None`, regardless. The #link(<iterator-contract>)[iterator specification] spells out the consumption rules for individual methods.

=== Why this boundary?

#link("https://www.cs.ubc.ca/~alexsumm/lib/exe/fetch.php?media=bilymathejawolffmuellersummers21.pdf")[Modular Specification and Verification of Closures in Rust] shows why closure contracts need captured state and a description of actual calls, and demonstrates a first-order encoding. #link("https://doc.creusot.rs/creusot_std/std/ops/trait.FnMutExt.html")[Creusot’s mutable closure contract] explicitly relates pre-call state, arguments, post-call state and result. #link("https://arxiv.org/abs/2210.09857")[Compositional Reasoning for Side-effectful Iterators and Iterator Adapters] separates one step from accumulated effects; #link("https://doc.creusot.rs/creusot_std/std/iter/trait.IteratorSpec.html")[Creusot’s iterator interface] composes observations using `produces` and checks completion separately. Borrow these specification ideas, not Rust's ownership guarantees. #link("https://gitcode.com/Cangjie/cangjie_docs/blob/25eaa892874ab1d0cd77c1748b632f31230a818f/docs/dev-guide/source_en/function/closure.md")[Cangjie’s closure rules] allow a captured reference to mutate its object's fields.

Inlining a lambda works at one known call site but cannot justify a separately checked library for future callers. Requiring all callbacks to be mathematical functions works for pure filters but excludes ordinary actions and folds. Use checked call contracts instead: direct calls and stable queries are the simple cases; expose state transitions when effects are part of the API. At the Viper boundary a contract can be checked as a method with an explicit closure environment. An abstract call is admissible only when its target conforms or is a named trust assumption. Cache clients against the call contract, capture/ownership conventions and cursor protocol they used, not a particular closure body they never inspected.
