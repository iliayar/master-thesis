= Cangjie verification with LLM agents

The developer specifies what the program must do. The LLM supplies the proof. The thesis asks whether, after a source change, the agent can repair that proof without making the developer rewrite proofs of callers whose guarantees have not changed.

== Scope and guarantee

The unit of verification is a sequential Cangjie package. The subset includes bounded integers, booleans, structs, enums, generic types, classes, functions and function values, branches and loops. It includes direct interface implementations and the abstract-class features needed for iterators: a concrete subclass may inherit a method or implement an abstract one. This is not a claim about arbitrary inheritance. Translation must preserve executable behavior, including which body runs, the order of effects and the distinction between arithmetic that wraps and arithmetic that can fail. Concurrency, exception handling and verification of the full standard library are outside the claim.

For inputs satisfying a function's precondition, verification establishes that the modeled operations are safe and that the postcondition holds if the function returns. It does not establish that the function terminates. The result depends on the translations, verifier and explicitly trusted assumptions. An unsupported package may be rejected or its contract explicitly trusted by the developer; it is not reported as verified.

A throwing branch in a supported body must be proved unreachable under its normal-call precondition; it cannot be erased. Code that crosses an unsupported boundary, such as a native UTF-8 routine, needs an explicit developer-trusted contract to be used in a proof. Its callers may be verified under that assumption; the routine itself is not verified.

== What the agent may change

FormalCangjie is a typed representation of Cangjie with a separate proof layer. The translator preserves the executable program and the developer's requirements. The agent may add assertions, loop invariants, proved lemmas and contracts for private helpers that have no developer contract. Every caller must establish any new helper precondition. The agent cannot change a requirement, redefine what it means, add an axiom or skip a check.

Viper checks the result. If a proof fails, the agent receives the failed obligation and can revise its proof. A revision is accepted only when every required body and proof obligation is accounted for. A timeout or an incomplete translation leaves the revision unverified.

== What contracts must express <language-trial>

A contract describes the result of a call and how it changes the state visible to its caller. Permissions say which state the caller and callee may read or modify. They do not say what change is correct. For example, an operation that replaces one element of a collection needs permission to write, but its contract must also say that the other elements keep their values. That requirement should not depend on how the collection is stored.

Use `@Predicate` with erased ghost arguments to relate an object's representation, the permissions it owns and its abstract value. Clients can name the old and new values without opening the representation. Ghost values can include an ordered sequence of node identities as well as payloads: two equal elements may still have different handles. Recursive predicates and checked fold/unfold steps let a proof split ownership and reassemble it after an edit. Copying a handle copies no permission. Constructors establish the class invariant; public methods restore it before returning or calling code that relies on it.

Loop invariants describe what holds on each actual entry to the loop body. Lemmas justify reusable proof steps. Unlike executable functions, proof computations must terminate and must not change executable behavior.

== Calls through functions and abstract methods

A function type says which arguments and result are legal, not what the function does. Give a function parameter a call contract: what must hold before each invocation, which resources it may use, and how the result and returned resources relate to the entry state. When a named function, bound method or closure is supplied, check its body against that contract or prove that its checked contract implies it. Include captured objects and globals it uses. Storing a closure does not execute its body or duplicate its permissions. A caller that retains it must retain the required resources or obtain them again at invocation.

An indirect call uses only that checked contract. The caller establishes the precondition on each actual argument and threads the returned state into the next call. A stable, read-only predicate may describe a mathematical filter; a stateful predicate describes the decisions and effects of the calls that actually ran. A postcondition never reruns a callback.

For a call through an interface or abstract class, check the caller against the declared method contract and dispatch as Cangjie does. Each possible target, including an inherited concrete body, must accept every call the declaration permits and return at least its promised result and permissions, without additional effects. Check conformance when a concrete type enters the verified program; reject an unchecked target unless the developer explicitly trusts its contract.

== Iterator and collection contracts

Use an ordinary `@Predicate` for the right to advance one cursor. Its `next()` contract relates the old position, the returned `Some(x)` or `None`, and the new position. The concrete producer supplies the rule for reading the backing collection. Aliases share a position; `iterator()` promises a fresh position only if its implementation establishes one. An adapter must account for each poll and callback at the point it occurs, including during construction if it polls there. One `None` need not imply permanent exhaustion, and a filter with no matching element need not terminate on infinite input.

The public iterator contract exposes the step relation but hides the cursor's representation. A factory states which relation its result implements: for a filter, each output step consumes rejected candidates in order, then either consumes and yields the first accepted candidate or observes the source's end. It calls the predicate once per consumed candidate, never on end. The subclass proves this rule; a client holding the result as `Iterator<T>` can use it without knowing the subclass. An arbitrary `Iterator<T>` with no such guarantee cannot be assumed to filter.

The same permission rule applies outside iteration. A list operation that moves nodes transfers membership without invalidating the handles themselves; membership means reachable from the current list, not merely carrying its owner field. A string and its rune cursor may share a stable UTF-8 buffer, but neither can promise a stable value while a raw alias retains permission to overwrite it. Byte offsets and rune positions are distinct.

== When a caller proof survives an edit <pipeline-replay>

Recheck the changed implementation. An unchanged caller can keep its proof if the guarantees it used and its other assumptions still hold. These include the call contract, cursor protocol and any trusted dependencies. Changing a closure or adding a subclass requires checking its conformance, not reopening every caller that used only the unchanged contract. When a contract changes, check whether it still accepts every previously permitted call and preserves every promised result, state change and permission. If that cannot be established, recheck the affected callers. Proof hints may be tried again; they are not evidence that the revised program is correct.

== Evaluation

The first iterator trial uses the pinned standard-library `FilterIterator` with an `Iterator<Int64>` source and a stored callback that counts candidates and accepts odd values. Two aliases demand successive results. On inputs 0 through 4, both the original and a mutant that calls the predicate twice yield 1 and 3. Only the original calls the predicate once per candidate. Construction and repeated exhaustion make no calls.

Silicon verified the original Viper encoding for finite ranges with counter headroom, including the callback body and dispatch to both concrete iterator bodies. It rejected the mutant because the counter increase no longer equals the number of inputs consumed. The replay (`experiments/stdlib/filter/replay.py`) uses a fixture-specific lowering, not a general Cangjie frontend; it does not establish the result for arbitrary callbacks or iterator subclasses.

A second trial found a defect in the pinned #link("https://gitcode.com/Cangjie/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/collection/array_deque.cj#L149-L172")[`ArrayDeque.grow`]. A caller removed the first of four elements, then called `reserve(6)`. Capacity grew and size stayed three, but `[20, 30, 40]` became `[0, 0, 20]`. The contiguous branch copied *from* slot zero *to* the old head instead of the reverse. Silicon rejected preservation of the element sequence. Swapping those offsets in a temporary build preserved the native result and verified in the `grow`/`reserve` model, including wrapped, empty and transiently full rings. This assumes successful allocation, the array-copy contract and representable growth arithmetic; it is not verification of the whole class. Replay: `experiments/stdlib/deque/replay.py`.

The existing hand-written Viper models cover `Option.flatten`, the presence case of `getOrThrow`, and `LinkedList.reverse`; they do not establish end-to-end translation or whole-class coverage. Further checks must compose `splitOff`, a retained node handle and cursor invalidation under one list contract, and distinguish verified string clients from the native operations they trust. The #link("http://thesis.pc.l/research-stdlib.html")[class-level specifications for Option, LinkedList, Iterator and String] are the targets for these checks, not their results.

Compare repair with and without access to the changed function's previous contract. Keep the current requirements, tools and repair budget fixed. Measure how often a valid edit is verified without human proof work, how many caller proofs need revision and what the repair costs. Count failures and check that incorrect edits are rejected. A weaker requirement or a newly trusted assumption is not a successful repair. Lower maintenance cost is the hypothesis, not a result.

#link("http://thesis.pc.l/research.html")[Research notes and design alternatives]
