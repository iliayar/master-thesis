== Array: a view is not a copy <unchanged-array>

`std.core.Array<T>` is a value with three `let` fields: `rawptr: RawArray<T>`, `start: Int64`, `len: Int64` (`array.cj:11–16`, runtime `1e426a3198a4`). Copying that value does not copy a slot. If `v = a[1..3]`, writing `v[0]` writes `a[1]`; if `v = a[1..3].clone()`, it does not. A sequence of elements alone cannot distinguish the two contracts.

=== What the annotations mean

`V(a,b,o,n)` says the three fields of the struct value are `(b,o,n)` and `0 <= o <= o+n <= capacity(b)`. Capacity is immutable allocation metadata; model it by a shareable allocation fact established at construction, not a mutable field readable for free. `V` carries *no* slot permissions. `Cells(b,i,S,p)` owns `acc(slot(b,i+j),p)` and says that slot contains `S[j]`, for every `0 <= j < |S|`. Use `0 < p <= 1` for reads and `p = 1` for writes. Empty intervals require no slots. Logical value equality here copies a `T` without invoking its `==` or owning its referent. Unmentioned heap permissions and their values are framed. Overlapping aliases name the same slots; they do not supply a second copy of their permissions.

Below, free model variables are ghost parameters, not changes to signatures. Only the proposed directives are new; declaration excerpts stop at the original opening brace (or the intrinsic declaration). These are sequential, partial-correctness contracts; set aside resource exhaustion and runtime faults, including failures constructing error messages. Within that scope the *only* outcomes permitted on termination are normal return and the listed exceptions; `@Raises[E: condition]` is proposed syntax for a postcondition on the `E` exit, not an implemented feature.

```text
@Requires[V(this,b,o,n) && (ok ==> Cells(b,o+index,[x],p))]
@Ensures[ok && Cells(b,o+index,[x],p) && result == x]
@Raises[IndexOutOfBoundsException: !ok]
@Frozen
@OverflowWrapping
public operator func [](index: Int64): T {
```

Here `ok = 0 <= index < n`. Because `n` is a nonnegative `Int64`, the body's wrapping `UInt64` comparison rejects precisely `!ok`; only the other branch must establish bounds and permission for `arrayGetUnchecked`. `get(index)` instead returns `None` or `Some(x)`. The checked setter uses the same guard: on success exchange one full cell containing the old value for that cell containing `value`; on failure no cell changes (`array.cj:95–132`).

```text
@Requires[V(this,b,o,n)]
@Ensures[unitStep && legal && V(result,b,o+lo,hi-lo)]
@Raises[IllegalArgumentException: !unitStep]
@Raises[IndexOutOfBoundsException: unitStep && !legal]
@Frozen
public operator func [](range: Range<Int64>): Array<T> {
```

`unitStep = range.step == 1`. On that path `lo` defaults to zero, `hi` to `n`; use the supplied endpoints when present, adding one with *signed 64-bit wrap* to a supplied closed end. `legal = 0 <= lo <= hi <= n`. Thus `n..n` is a legal empty view, and a closed `Int64.Max` end is not silently treated as an unbounded end. The wrapper calls `rangeSlice`, `normalize` and `isLegal` (`array.cj:138–141,208–251`); no element is read. The range setter checks step, then bounds, then equal lengths (`IllegalArgumentException` on mismatch) before copying. `slice(start,len)` returns the same kind of view, but actually evaluates `start + len` after its negative guards: an overflowing sum needs the selected arithmetic mode's outcome, not the range subscript's `@OverflowWrapping` contract. `splitAt(mid)` returns adjacent views (two copies of `this` when empty); an out-of-range midpoint raises `IllegalArgumentException`.

```text
@Requires[V(this,b,o,n) && Cells(b,o,S,p) && |S| == n]
@Ensures[Cells(b,o,S,p) && exists c: V(result,c,0,n)
         && Cells(c,0,S,1) && (n > 0 ==> fresh(c))]
@Frozen
public func clone(): Array<T> {
```

`fresh` is relative to the entry heap. Empty `clone()` calls `Array<T>()`; no distinct empty backing identity is required. Otherwise the source allocates `len` slots with `unsafe { zeroValue<T>() }`, invokes the bulk intrinsic and constructs a view at offset zero (`array.cj:273–282`). A sound allocation summary gives exclusive *writable storage*. An internal zero representation is not necessarily a readable public `T`. Track which slots have been initialized; copying initializes the entire published window, without examining the previous destination values. For `filter` and `filterMap` only an initialized prefix is published; the unused capacity need not supply public elements.

=== Retain the bulk intrinsic; check the wrapper

For the following raw contract case, `S` and `D` are the physical source and destination slot intervals at the supplied starts of length `copyLen`. `bounded` requires nonnegative length and both intervals within their allocations (one-past is valid for an empty interval). `CopyPerm(S,D)` owns full write permissions on `D` and a positive fraction on `S` minus `D`, with readable, initialized values on all of `S`, including the intersection. Its definition does not read the previous contents of destination-only storage. `values(S)` is the ordered sequence read with these permissions. No resources are counted twice. The postcondition returns the *same fractions*, marks all of `D` initialized and frames every logical slot outside `D` (including source-only slots). `snapshotCase` restricts the proposed leaf summary to a representation and size for which the backend gives a whole-range move, or a separately justified disjoint copy. It is not a precondition imposed on public `copyTo`.

```text
@Requires[bounded && snapshotCase && CopyPerm(S,D)]
@Ensures[CopyPerm(S,D) && initialized(D) && values(D) == old(values(S))
         && values(S minus D) == old(values(S minus D))]
@Intrinsic
func intrinsicBuiltInCopyTo<T>(src: RawArray<T>, dst: RawArray<T>, srcStart: Int64, dstStart: Int64, copyLen: Int64): Unit
```

*Overlap has a size boundary.* Neither `copyTo` nor the range setter rejects shared backing. `CodegenCHIR/array_copyto.cj` in the upstream compiler tests expects `[1,2,2,3]` after shifting two entries of `[1,2,3,4]` right, then `[1,2,3,3]` after a shift left. This is a test oracle, not a proof. In compiler `e63751cc0def`, `CJNativeIRBuilder.cpp:1323–1354` emits `CreateMemMove` for a known reference-free layout; generic/reference-bearing layouts use separate copy intrinsics. Runtime `CompilerCalls.cpp:359–377,1881–1941` uses `memmove_s` or collector barriers; for example `IdleBarrier::CopyRefArray` chooses forward/backward by address and skips identical addresses. These support snapshot reasoning for individual moves on those paths, not a generic proof of GC correctness.

`IntrinsicsDispatcher.cpp:218–266,274–316` computes a byte extent and can emit successive chunks in increasing offset order. A sequence of individually overlap-safe moves is not in general a snapshot of the whole range: an earlier destination may intersect a later source. Model the chunk transitions or prove they refine the snapshot for the selected layout and ranges. Small passing overlap tests do not justify a universal axiom; missing evidence is not a public disjointness requirement.

`copyTo(dst,srcStart,dstStart,copyLen)` (`array.cj:319–340`) first returns for *any* starts when `copyLen == 0`: no offset arithmetic and no permissions on elements. Negative length raises `IllegalArgumentException`; for positive length, negative or out-of-window starts or insufficient remaining length raise `IndexOutOfBoundsException`. All these checks precede any write. On success prove raw bounds from both view bounds and the subtraction-based remaining lengths, translate *both* offsets, then instantiate the applicable leaf case. Short `copyTo(dst)` instead throws `IllegalArgumentException` for a short destination. A valid empty *range assignment* can actually reach the intrinsic with length zero, so its no-access case must also be specified at the leaf. The proof of `clone` needs only a fresh disjoint destination; the public `copyTo` proof needs the alias cases too.

=== Remaining surface and proof obligations

- *Build and rearrange* (`array.cj:27–60,143–148,175–188,284–311,360–431,445–511,582–597,694–747`). Empty/repeat/initializer constructors establish length and initialized contents (negative raw size: `NegativeArraySizeException`; initializer calls in increasing index order). The internal raw-view constructor must require `V`'s bounds; it does not check them. `fill`, `reverse` and `swap` update only the view; `swap` rejects either invalid index with `IllegalArgumentException`. `clone(range)` is a strided copy, not a unit-step view: it handles either sign of nonzero step and uses wrapping `Int64` arithmetic for the length. `concat`, `repeat`, `step`, `take`, `skip`, `intersperse`, `zip`, `enumerate` and `flatten` require size/offset arithmetic proofs and initialization of the result. `repeat` rejects `n <= 0`, and for positive `n` on an empty input returns `this`.
- *An implementation obligation that fails.* The non-OHOS `skip` copy branch (`array.cj:499–501`) constructs the result with the original view's start, although `toRawArray` (`:18–25`) placed the copied window at offset zero. The result descriptor does not generally satisfy `offset + length <= capacity`. The source-level repair is to use the new backing's zero offset, as `take` does. Do not repair the proof by requiring an unsliced receiver. No upstream change was made.
- *Callbacks and search.* `map`, `filter`, `flatMap`, `filterMap`, `forEach`, `all/any/none`, `fold/reduce` need contracts for the actual callback calls, their order, short circuits and exceptional effects; a callback with a writable alias cannot be treated as a stable mathematical function. Many combinators are `@When[env != "ohos"]`. `array_common.cj:48–394` adds size/emptiness, `toArray` (clone), formatting, elementwise equality, containment, scalar/subarray first/last search and trim/prefix/suffix views. Preserve equality/formatting call effects; a negative search start is clamped, not rejected, and `lastIndexOf(...,fromIndex)` searches down *to* that lower bound. Trim can return a newly constructed empty descriptor.
- *Observation and escape.* `first`/`last` give `None` when empty. `ArrayIterator` (`array_common.cj:399–423`) stores the descriptor, end and mutable cursor: `next` reads a live slot, not a construction-time snapshot; supply its read permission at each step or retain a stable read loan. Raw acquire/release (`:425–456`) adds/subtracts `array.start`; require a matching live borrow/pin token, account for foreign writes, and recover permissions only after release. The deprecated public handle constructors cannot mint such a token.

*Status.* These are contracts and source-level proof obligations, not a verified `Array`. The deque experiment (`experiments/stdlib/deque/reserve.vpr:9–26`) models successful allocation and a distinct-buffer splice for its client; it does not translate `Array.copyTo`, its bounds checks or its native implementation. What remains is to lower these actual generic struct bodies, machine arithmetic, range flags, callbacks and exceptional exits, checking loop invariants and permission transfers against contracts for raw allocation, size, indexed access and bulk copy. Trust or validate those leaves per compiler/runtime configuration; never install the desired wrapper postcondition as a global axiom.
