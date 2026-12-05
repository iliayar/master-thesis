== LinkedList: membership belongs to a list, not to a handle <list-contract>

#link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/collection/linked_list.cj")[`LinkedList<T>` and `LinkedListNode<T>`] expose both an ordered sequence and stable node identities. Reversing two nodes with equal values is observable through their handles. Splitting a list moves the *same* handles to another owner; copying its values into a new list does not.

=== One representation, many handles

```text
@Predicate List(l, I, S, v)      // header + reachable node fields
@Predicate Cursor(it, l, v0, D)  // private traversal state; not List(l,...)
```

`I` is the entry sequence of distinct node identities, `S` the corresponding entry sequence of stored values, and `v` the list's structural version. `List` owns the header and, for each `I[i]`, the owner, two links and item slot. Size is `|I| = |S|`; head/tail and both links are exactly the endpoints/neighbours in `I`, `None` beyond either end. Each member's owner is `Some(l)`. The converse is *not* an invariant (see `clear`). A handle is just a reference: duplicating it does not duplicate field permissions. A reader borrows a share and returns it; a writer takes exclusive permission to changed slots and returns the updated state. Disjoint lists may share payload references, not member nodes. Nothing here owns an element's transitive heap.

These are sequential normal-return rules, not exception or rollback guarantees. Require a well-formed input, available allocation, representable `Int64` arithmetic (including version increments and result lengths), and normal return of invoked element, traversal and callback operations. Unmentioned fields and disjoint resources are framed.

=== Construction and observation

- `init()` produces a fresh empty list at version zero. `init(elements: Array<T>)` copies in array order; `init(elements: Collection<T>)` uses the values *yielded* by its terminating traversal. Borrow stable input and the collection's iteration contract; do not infer an order from its `size`. `init(size, initElement)` requires `size >= 0` and calls the initializer once at each index `0 .. size-1`, in order (no calls at zero). All three populated forms append into fresh nodes: version equals the number appended, and stored values are not deep copies.
- `size`, `isEmpty()` return `|S|`, `|S| == 0`. `first`, `last` return optional endpoint values; `firstNode`, `lastNode` optional endpoint identities. `nodeAt(i)` returns `Some(I[i])` exactly in bounds, otherwise `None`, including negative indices. `toArray()` returns an independent array of slots containing `S` in order.
- Given `n = I[i]`, `n.prev`, `n.next` project the optional neighbours and `n.value` returns `S[i]`. Setting `n.value = x` replaces just `S[i]`, leaving `I` and `v` unchanged. The node accessors throw `IllegalStateException` on a removed node (`_list == None`); this check is weaker than reachability.

=== Structural edits and transfer

- `addFirst(x)` / `addLast(x)` insert at the respective end. `addBefore(n,x)` / `addAfter(n,x)` require `n = I[i]` and insert on that side. Insert the returned fresh identity in `I` and `x` at the same position in `S`; advance `v` by one. `remove(n)` has the same membership premise: return its old value, erase the pair and advance `v` by one; its old aliases persist but the node's owner becomes `None`. `removeFirst()` / `removeLast()` do that at the endpoint and return `Some(value)`; on empty return `None` without changing `v`.
- `removeIf(p)` visits in entry order under the callback rule below. Erase precisely the pairs whose calls returned true, clear their owners, preserve the order of survivors, advance `v` by the number erased. The body saves `next` before calling `p` and checks the version after *each* call; a changed version throws `ConcurrentModificationException`. This is not a guard against a value-only write, nor a rollback of earlier deletions.
- `reverse()` reverses both `I` and `S` and advances `v` once, even at size zero or one. `splitOff(n)` requires `n = I[k]`. It cuts *before* `n` and returns a fresh header; it neither allocates replacement nodes nor copies values:

```text
List(l, I, S, v)  ->  List(l, I[:k], S[:k], v+1)
                    * List(result, I[k:], S[k:], 0)
```

  Here `*` separates the two ownership footprints. The old suffix handles now designate members of `result`; the old prefix handles stay valid for `l`. Both new boundary links are absent, including when the prefix is empty. The result version is zero, not the suffix length: the implementation retags the nodes and sets the new size directly.

- `clear()` establishes `List(l, [], [], v+1)` even if already empty. *Not* a bulk `remove`: the pinned body resets only the header, never clearing former nodes' owners or links. A retained old handle can still read its item and walk the abandoned chain. Even `l.remove(old)` can pass `checkNode` (owner identity only) and decrement the empty header's size. Hence the safe mutator premise above is *current membership*, not a successful owner check. Clients relinquish membership-based access to the old chain; a specification promising detached handles would need a different implementation.

=== Cursor protocol, not a value snapshot

`iterator()` returns a fresh `Cursor(it,l,v,I)`; `forward(I[k])` starts with `D = I[k:]`, `backward(I[k])` with `D = reverse(I[:k+1])`. `D` denotes the remaining *identities*, not captured payloads. Given exclusive cursor state and a read share of the current list at the captured version, `next()` on `D = [n] ++ rest` returns `Some(current value of n)` and returns the cursor with `rest`. On `[]` it returns `None` and leaves the cursor empty. The cursor does not retain the list permission between calls. Two fresh cursors advance independently; `it.iterator()` aliases the *same* cursor.

Every `next()` checks version equality *before* moving or testing exhaustion: mismatch throws `ConcurrentModificationException` even after `None`. A member value write therefore remains visible to a cursor that has not passed it. The stronger member premise for `forward` / `backward` is deliberate: the source rejects an ownerless mark but accepts one owned by another list or abandoned by `clear`. In that case it follows the mark's links while checking the *receiver's* version, not the chain's. No receiver-traversal guarantee applies.

=== Eager results and callback effects

For each invocation, lend the callback its declared resources `E`: on the actual argument it must terminate normally, return its specified result and restore the promised `E'` for the *next* call. `E` can include a separate counter or output buffer; it cannot interfere with the traversed list's header, links or item slots, or invalidate another input being read. The equations below use the *ordered trace of actual returns*, not a presumed pure function of `T`. Element comparison and rendering need analogous call contracts; pure mathematical equality or formatting requires that additional premise.

The following methods, including the `zip` and `enumerate` extension, are gated by `env != "ohos"`. List-valued results preserve inputs and own fresh nodes, with version equal to result length.

- `step(c)` requires `c > 0` and takes indices `0,c,2c,...` below length; `take(c)` / `skip(c)` require `c >= 0` and take/drop the prefix of length `min(c,|S|)`. `intersperse(x)` inserts one `x` between adjacent elements only.
- `filter`, `map`, `filterMap` call once per element, respectively retaining true inputs, collecting all returned values, or collecting only `Some` payloads. `flatMap` concatenates the returned lists' value sequences as read immediately after each call; each must supply readable list state while copied, not transfer ownership (it may even be the input). `zip(other)` borrows both inputs, including the aliased case, and pairs equal indices up to the shorter length. `enumerate()` pairs each value with its zero-based `Int64` index.
- `forEach` executes the whole effect trace and returns `Unit`. `all` stops on first false (default true); `any` / `none` stop on first true (defaults false / true). `fold(z,f)` threads the accumulator left to right from `z`, including the empty case. `reduce(f)` returns `None` on empty, otherwise `Some` of the same left fold from the first value over the tail. No calls on a singleton for `reduce`.
- Separate, ungated extensions: for `T <: Equatable<T>`, `==` returns true on identical list references, false on unequal sizes, otherwise compares corresponding elements left to right until first failure; `!=` negates that result. For `T <: ToString`, `toString()` uses #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/collection/array_list.cj#L1150-L1166")[`collectionToString`] and `StringBuilder` to render `[]` or bracketed element renderings separated by `", "`.

=== A client that keeps a suffix handle

```text
l = LinkedList<Int64>(); a = l.addLast(10); b = l.addLast(20)
r = l.splitOff(b)          // l: ([a],[10],3) * r: ([b],[20],0)
it = r.forward(b)          // cursor captures r at 0, D = [b]
b.value = 21; l.reverse()  // r still at 0; prefix version now 4
it.next() == Some(21); it.next() == None
```

The split postcondition supplies the membership and permission for `r.forward(b)` and the write through `b`. Separation frames `r` across `l.reverse()`. Final state: `List(l,[a],[10],4)`, `List(r,[b],[21],0)` and the exhausted cursor on `r`. Reversing `r` instead would break the normal-return premise of the very first `next()`.

*Scope.* #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/collection.cj")[`Collection<T>`] calls for `size`, `isEmpty`, `toArray` and inherits #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/iterator.cj")[`Iterable<T>.iterator`]; the concrete list supplies all four. It does *not* implement the separate #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/collection/list_interface.cj")[`List<T>`] indexing/bulk API. Generic pipeline functions, `Iterator<T>` consumers/adaptors and #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/unittest/diff/collections.cj#L98-L103")[unit-test pretty printing] are separate contracts, not additional mutations of this class.
