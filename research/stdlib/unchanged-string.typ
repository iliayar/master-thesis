== Unchanged String: proving a byte window denotes text <unchanged-string>

In the #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/string.cj")[`cjnative` implementation of `std.core.String`], `myData` is a `RawArray<UInt8>`; `start` and `length` are `UInt32`. Neither a rune count nor a validity flag is stored. The following proposed directives precede the original declarations; no field, body, compiler attribute or intrinsic is replaced.

Let `Text(s,B,q)` carry a positive read share `q` of the backing extent and each byte slot in the half-open window starting at `s.start`, with contents `B`, length `s.length`, end within the allocation, and `B` valid UTF-8. Struct descriptors are immutable values; the shared slots are not. `OwnArray(a,X)` carries the array descriptor/extent and full permission to its result slots, whose contents are `X`. The sequence arguments are ghost snapshots, not fresh copies. `B` for `"é"` is `[0xC3,0xA9]`: `size` is 2, `get(1)` is `Some(0xA9)`, and `runes()` yields just U+00E9. The byte subscript throws `IndexOutOfBoundsException` where `get` returns `None`; neither rejects an in-range continuation byte.

=== Worked rule: byte lookup followed by extraction

*Public contract.* Let `Bytes(s,B,q)` mean that `s` has byte sequence `B` under a read share `q`. For any `i: Int64`, `s.get(i)` returns the same resource and `if 0 <= i < |B| then Some(B[i]) else None`. No index precondition and no UTF-8 boundary test: `s.size` counts bytes. This is a contract to derive from the #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/string.cj#L123-L131")[unchanged body], not an axiom about `get`.

+ *Backing storage.* Opening `Bytes` reveals `(myData,start,length) = (a,o,n)`, `n = |B|`, and `0 <= o <= o+n <= capacity(a)` in mathematical integers. For each `0 <= j < n`, it supplies `acc(slot(a,o+j),q)` with `0 < q <= 1` and initialized byte `B[j]`. An empty window needs no slots. Construction must establish this predicate; copying the descriptor does not copy its permissions.
+ *Branch condition.* Under `@OverflowWrapping`, `UInt64(i)` denotes `i mod 2^64` with nonnegative remainder. `UInt64(n)` is exactly `n` because the stored length is `UInt32`. A negative `Int64` therefore compares at least `2^63`, greater than every possible `n`; a nonnegative one keeps its value. Thus the original `>=` guard selects exactly `i < 0 || i >= n`. That branch returns `None` without reading a slot.
+ *Primitive call.* On the other branch, `0 <= i < n`. Widening the `UInt32` start to `Int64` is exact; `o+i < 2^33`, so the executable addition cannot wrap here. The storage predicate gives both `0 <= o+i < capacity(a)` and permission to that slot. The versioned contract of `arrayGetUnchecked` requires a live backing, an in-bounds initialized slot and positive read permission; it returns that slot's value without throwing, writing or consuming the permission. Hence the read is `B[i]`; the source's implicit lift to `Option<Byte>` returns `Some(B[i])`. Refold the same `Bytes` on return.
+ *Caller obligation.* `getOrThrow()` requires `Some(x)` and returns `x`. The postcondition of `get` supplies it under `0 <= i < s.size`; composition then yields `B[i]`. Without that fact, extraction is not justified: even `i < s.size` alone admits `i = -1`. The lookup itself remains legal. No caller needs to unfold `Bytes` or reason about the unsigned comparison.

=== A slice checks endpoints, not just bounds

For the range overload (`string.cj:1200–1234`), take `l = range.start` (the body does *not* consult `hasStart`); `h` is `size` if the end is omitted, otherwise `range.end`, incremented with `Int64` wrapping for a closed end. Write `unit` for `range.step == 1`, `bounds` for `0 <= l <= h <= |B|`, and `cuts` for both offsets being code point boundaries. On valid bytes a boundary is the end or an offset whose byte is not `10xxxxxx`. In the following slice contract, `fits` says that on an accepted nonempty slice the absolute offset `Int64(this.start) + l` fits `UInt32`: `sliceUnchecked` passes an array view to `String(Array<UInt8>)`, which narrows its start. The constructor's length check is not an offset proof.

```text
@Requires[Text(this,B,q) && fits]
@Ensures[Text(this,B,q) && unit && bounds && cuts && View(result,this,l,h)]
@Raises[IndexOutOfBoundsException: Text(this,B,q) && unit && !bounds]
@Raises[IllegalArgumentException: Text(this,B,q) && (!unit || (bounds && !cuts))]
@OverflowWrapping
@Frozen
public operator const func [](range: Range<Int64>): String {
```

`fits` is an intermediate proof obligation, not a proposed new public restriction. To count this overload as covered on its intended domain, derive it from the construction and slicing invariants, or specify the actual conversion outcome. Until then this is a conditional example.

`View` is a relation on descriptors: the empty result is `String.empty`; otherwise it has the same backing, offset `this.start + l` and length `h-l`. Its bytes are therefore `B[l:h]` under the *returned* read permission. To lend out the result, split that permission; the method did not mint a second share. `"é"[1..1]` is in bounds and empty, but still throws `IllegalArgumentException`: both endpoint checks precede the empty-result branch. The allowed terminating outcomes here are exactly normal, `IndexOutOfBoundsException`, or `IllegalArgumentException`, subject to their mutually exclusive guards and assuming ordinary runtime services (including exception construction) succeed. `@Raises` and this restriction on outcomes are proposed, not implemented; exceptional implications alone would not exclude another exception.

=== Where the rune count actually comes from

```text
@Requires[Text(this,B,q)]
@Ensures[Text(this,B,q) && OwnArray(result,decodeUTF8(B))]
@Frozen
@OverflowWrapping
public func toRuneArray(): Array<Rune> {
```

`toRuneArray` allocates `utf8RuneSize(myData, Int64(start), Int64(length))` slots. Below 32 bytes that helper counts non-continuation bytes in a Cangjie loop. At 32 or more it calls `acquireRawData(arr)`, passes the returned base *plus* `start` to the following #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/native.cj")[foreign declaration], then subtracts `start` to release the original base.

```text
@Requires[PinnedRead(str,len,B,q)]
@Ensures[PinnedRead(str,len,B,q) && result == nonContinuationCount(B)]
@FastNative
foreign func CJ_CORE_StringSize(str: CPointer<UInt8>, len: Int64): Int64
```

`PinnedRead` borrows a live, addressable `len == |B|` byte region of the pinned backing, with read share `q` and snapshot `B`; it gives no permission to write, read beyond the region, retain the pointer, or release the caller's pin. The acquisition/release intrinsics must bridge that borrow to the managed slots without changing them, and keep the base stable until matched release. The #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/native/string.c")[C implementation] counts `(byte & 0xC0) != 0x80` or dispatches to #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/native/string_SIMD.c")[`FastSize`]. The trust assumption is that the linked ABI, dispatch and enabled backend implement *that count and frame*, not that they validate or decode UTF-8: 32 bytes of `0xFF` count as 32 but encode no scalars.

Only for valid `B` does each counted byte start exactly one scalar. This lemma gives the allocation length. At loop entry `i - start` is a boundary and the first `j` output slots decode precisely `B[0:i-start]`; while bytes remain, `j` is below the allocation length. `Rune.fromUtf8` (`char_extension.cj:169–179`) calls the checked 2/3/4-byte helpers in #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/string_common.cj")[`string_common.cj`]; their width and scalar-value postconditions advance both indices. This is a proof obligation for the original loop, not an axiom about `toRuneArray`. Normal completion additionally depends on allocation; the postcondition is not a no-failure guarantee.

=== What remains for the rest of the public surface

- *Establishing the window.* Empty and rune constructors, `fromUtf8`, `checkUtf8Encoding`, and `fromUtf8Unchecked` need separate encoding, validation and copy contracts. `fromUtf8` calls `checkInvalid` before cloning and can throw `IllegalArgumentException`; unchecked copying does not establish validity. `withRawData` shares an array window and `rawData` exposes it again: require representable offsets and a stable valid window to obtain `Text`, not write permission through a surviving alias. `toArray` and `clone` use `intrinsicBuiltInCopyTo`; `toString` returns `this`.
- *Byte algorithms.* ASCII predicates/case/trim, lexicographic comparisons and hashing need byte-level loop or helper proofs; equal bytes must hash equally, not uniquely. Byte search and comparison have 32-byte intrinsic paths: `vectorIndexByte32` must return the *first* matching lane and `vectorCompare32` the first differing lane, or 32 if none. String search, prefix/suffix tests and nonempty `count` also reach native routines. Empty-pattern `count` instead uses the rune count plus one. Search offsets are bytes; native contracts must account for sliced and possibly overlapping read windows.
- *Building results.* Concatenation, repetition, joining, padding, prefix/suffix removal, replacement and eager splitting need sequence equations, byte-size guards, allocation/copy frames and exceptional paths. `CJ_CORE_CountAndIndexString` used by split/replace returns either null or an owned buffer of count and ordered match offsets; prove bounds and discharge the matching free on each applicable path. Do not equate eager and lazy split without checking the last-field branch (`StringLazySplitIterator.getString`, `resLen != 1`).
- *Traversal and user code.* `iterator`, `runes`, `lines` and `lazySplit` retain backing bytes and own mutable cursor positions. `String(Collection<Rune>)` sizes a buffer from the reported collection size before draining an abstract iterator; its bound and iterator effects need contracts. The predicate trim overloads must thread a callback's permissions and state in visit order without invalidating the window. A scalar sequence alone describes none of these effects.

Byte/rune sequences, permissions and loop invariants can state these obligations. Checking the unchanged implementation still needs source lowering for its machine arithmetic, range and exception branches, a managed-slot/pinned-pointer permission bridge, and reviewed per-intrinsic/FFI contracts or independent native proofs. The existing iterator fixture concerns an `Int64` source; it does not check this `String`, its decoder or either native counting path.
