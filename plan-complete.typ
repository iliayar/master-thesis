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

*Add — per-call termination.* `@Terminates` strengthens an executable contract: from any permitted entry this invocation returns. It is user-owned and inherited by implementations. *Without:* a divergent body satisfies any normal-return postcondition. *With:* prove termination of every reachable loop and call; recursive cycles, including cycles through dispatch, need a well-founded decrease. Do not treat an abstract call as breaking a cycle. The agent may supply checked measures, not assume termination. A guarantee for one call says nothing about a loop that repeatedly invokes it.

The long-term target is the standard-library data structures *as shipped*: add specifications and proof annotations, not replacement implementations. Preserve each executable declaration, branch, callback and intrinsic call. A separately reviewed bug fix changes the source baseline; restricting the input to hide the bug does not. Specifying an API, proving its Cangjie wrappers, and trusting its runtime primitives are three different results.

*Without:* a verifier can accept a caller even when the callee's body was omitted. *With:* require `for every required source obligation o: emitted(o) && proved(o)`; a declaration is no substitute for a concrete body.

== Cangjie subset

- Keep sequential packages, `Bool`, signed and unsigned 32/64-bit integers, structs, enums, classes, functions, branches and loops. Default arithmetic requires proof that overflow cannot occur; `@OverflowWrapping` preserves wraparound. Division requires a nonzero divisor in either mode.
- *Change — inheritance.* Instead of direct interface implementation only, also admit an abstract base class with inherited concrete methods and implementations of abstract methods. Calls through the base type use its contract. General inheritance and default interface implementations remain outside the subset.

  *Without:* direct interface implementation excludes an inherited `read()` that calls an abstract `value()`. *With:* verify `read` once against the base contract of `value`; each concrete override must meet that contract.

- *Add — generic code and function values.* Check generic bodies using only the operations promised by their type bounds. Admit named functions, bound methods and closures as values; a function type alone gives no contract for effects.

  *Without generic types:* proving `first` for integers does not prove it for references. *With:* check `first<T>(x,y) { x }` against `result == x` for arbitrary `T`. Logical value equality does not invoke an overloaded operator.

  *Without function values:* a method name alone cannot distinguish two bound receivers. *With:* a function value carries its target and environment; calling a bound method passes its captured receiver.

- *Add — indexed storage.* A view relates logical positions to locations in a live allocation. Its representation predicate records the extent, mapping and permissions; constructors must establish it. Reads require a valid position, initialized contents and a positive permission; writes require full permission. For a bulk operation, specify the values transferred, the locations left unchanged and the permitted overlaps.

  *Without:* two views can have equal contents but respond differently to a write. *With:* if `loc(v,i) == loc(w,j)`, the two positions name one cell; a write through one is visible through the other. Copying a view grants no permission.

- *Change — throwing branches.* *Without:* forbidding `throw` rejects even unreachable branches; erasing it hides failures. *With:* retain the branch. For example, under `@Requires[x >= 0]`, a throw guarded by `x < 0` generates `x >= 0 && x < 0 ⊢ false`.

  The public precondition declares the intended safe inputs. At each explicit `throw`, the entry facts and path condition must imply `false`; at each potentially failing operation or call, they must imply its safety precondition. Only *after* a call may its postcondition be used. The rule applies to callbacks and dynamic targets when invoked. A handler, `unsafe` block or agent-added assumption cannot discharge the obligation. No exceptional postcondition is needed in this profile.

== Intermediate Cangjie dialect

Keep three owners: user requirements, translator obligations, agent proof steps. The first two are not editable by the agent. The agent may add assertions, loop invariants and contracts for non-public helpers without user contracts. Every caller, including another helper, must establish the callee's precondition.

For `x / y`, the translator requires `y != 0` as well as the applicable arithmetic checks. Moving that condition to a private helper obliges every caller to prove it; it does not discharge it.

*Add — interface contract inheritance.* A method implementation inherits each contract declared by the interface methods it implements, even if the implementation has no annotations. The agent cannot edit or replace an inherited contract. It may supply the implementation's ghost state type and predicate or function definitions where the interface leaves them abstract and the user has not defined them.

*Change — permitted edits.* Also allow the agent to declare checked `@Lemma`s, call them in proof code and introduce erased local witnesses. No proof step may add an axiom, grant a permission or alter an executable result. User-defined assumptions remain user-owned.

*Without the edit permission:* the agent cannot introduce a reusable proof of `P(n)` for two callers. *With:* the agent may factor it into a checked `@Lemma`; induction on a nonnegative `n` uses `@Decreases[n]`. Each use must establish the lemma's precondition.

*Without the termination check:* two lemmas can circularly justify `false`. *With:* every recursive call must decrease a well-founded measure, including calls between lemmas; a cycle at the same measure fails.

== FormalCangjie <language-trial>

Keep `@Requires`, `@Ensures`, `@Assert`, `old`, `result` and explicit `acc` permissions. Assertion arithmetic is mathematical. A loop invariant holds on each actual entry to the body, not automatically on exit. Constructors establish the opaque class invariant; public instance methods open it on entry and restore it on return.

Permission to write `c.n` does not specify what to write. A postcondition such as `acc(c.n) && c.n == old(c.n) + 1` both returns the permission and rules out a no-op.

- *Add — ghost state.* Use the existing `@Predicate` with erased parameters, locals and finite sequences to relate owned storage to a logical value. Opening and closing a predicate must conserve its permissions. Predicate bodies may be recursive; proof computations must terminate and cannot write executable state.

  *Without a value model:* ownership and size cannot distinguish `[a,b]` from `[b,a]`. *With:* a contract `{rep(xs)} op() {rep(reverse(xs))}` specifies order without exposing storage. A checked observer for each position can express the same property; sequence syntax is not essential.

  *Without a local witness:* `old(x)` names method entry, not the start of a later phase. *With:* bind an erased local `k = x` at that point and use `k` in subsequent assertions.

- *Add — ghost types and functions.* `@Ghost` marks an erased declaration; its kind determines its use. A ghost enum defines a logical value type. A ghost function defines a pure expression, total on its declared domain; check its body, termination and any heap reads against its precondition. A call may appear in an assertion but cannot transfer permissions, select an executable branch or supply a runtime result. In contrast, `@Predicate` packages a resource and `@Lemma` proves a fact when called as a proof step.

  *Without:* a folded predicate cannot be the Boolean guard of `p ==> A` in Viper. *With:* declare `@Ghost func p(q): Bool` for the observation and keep ownership in a separate predicate. An executable query may promise `result == p(q)`; its executable body must establish the equality without evaluating ghost code.

- *Add — callback contracts.* State the required and returned permissions, result and change to captured or global state. Check the actual function against this contract when it is supplied. Establish the precondition at *each* call. Keeping a closure does not duplicate its permissions; it must retain the resources it needs or receive them when called. Restore any invariant the callback may use before invoking it.

  *Without an effect contract:* the same return value can hide one callback invocation or two. *With:* a callback specified by `{state(k)} f(x) {state(k+1)}` makes the difference observable. Pass its returned resources to the next invocation; do not assume purity or duplicate a captured permission.

- *Add — abstract state in method contracts.* An interface may declare an associated ghost type `Q`, abstract observations of `Q`, and predicates indexed by `Q`. Each implementation fixes its type and definitions once and proves the shared laws; it cannot redefine a law with a body. For a type parameter `C`, `C.Q` and `C.f` refer to the same implementation's model. A wrapper may reuse that model while defining its own ownership predicate. A constructor establishes the state its contract promises; copying a reference grants no permission. A caller may use only the model facts exposed by its contract.

  *Without abstract state:* a result type alone cannot say what a second call observes. *With:* `{state(q)} step() {exists r :: state(r) && transition(q,result,r)}` relates both calls without naming a concrete representation. A factory may transfer this permission to its result instead of returning it on the receiver.

== Translation from Cangjie to FormalCangjie

Preserve executable behavior, types and ownership of annotations. *Add — attachment check.* Resolve each annotation to its declaration or loop and type-check it before erasure. Preserve the compiler's resolved calls, conversions, enum construction, pattern bindings and control flow, including implicit operations. A no-op macro can test executable behavior; compiling it does not verify its contract.

*Without:* a name cannot distinguish two overloads. *With:* attach `(resolved declaration ID, typed contract)` before erasure; reject an unbound name or lost annotation.

== Translation from FormalCangjie to Viper

- *Change — value and heap semantics.* Copy struct and enum values; preserve identities of referenced objects. An enum match tests the constructor and binds its stored payload. Neither matching nor copying a reference grants permission to its fields. Lower field reads and writes with their required permissions; apply the source arithmetic policy to executable operations.

  *Without:* treating a struct copy as either an alias or a deep copy gets one of its fields wrong. *With:* copying `(tag, ref)` copies the tag and the reference, not the referenced object.

  *Without machine arithmetic:* treating a cast as the identity on mathematical integers can select the wrong branch. *With:* for a checked conversion prove the value fits its destination. For a wrapping conversion to `w` bits take the nonnegative residue modulo `2^w`, subtracting `2^w` if the destination is signed and the sign bit is set. Use the resulting value and signedness in comparisons.

- *Add — ghost declarations.* Lower a ghost enum to a Viper ADT, a ghost value function to a `function`, and an ownership assertion to a `predicate`. A proof lemma and an executable call both lower to `method`s, but only the lemma call is erased. Ghost type and value parameters do not enter the executable signature. For `ensures exists r :: P(r)`, a ghost output may witness `r`; the body must establish `P(r)` on every return.

- *Add — indirect calls.* Before dispatch through an interface or abstract base class, require a checked conformance proof for every admitted target and required method, including inherited ones. Substitute the target's fixed model into the interface contract. Starting with the interface precondition, call the verified implementation and prove the interface postcondition, including returned permissions and any successor-state witness. Separately discharge all interface laws, exception freedom and required termination. A bodyless interface method is a premise for client verification, not a proof of any implementation.

  *Without:* a body proved under `x > 0` may still violate a base contract accepting zero. *With:* check `{Pre_base} call override {Post_base}`, including returned permissions. The entry obligation `x >= 0 ⊢ x > 0` fails.

  Each call receives the state left by earlier evaluations in source order; results of effectful calls cannot be treated as independent.

- *Change — library assumptions.* Check library bodies against their declared contracts. For each admitted primitive without a verified body, record the resolved declaration, target, version and user-approved contract. At every use, including in `unsafe` code, prove the safety and permission preconditions; rely only on the stated return value, effects, preserved locations and returned permissions. Trust in a primitive does not extend to its caller. Proof distribution remains out of scope.

  *Without provenance:* the same postcondition can be a proof or an assumption. *With:* record which one supports each call; a changed primitive contract invalidates any dependent guarantee it no longer implies.

*Composition.* For successive calls `f(); g()`, first prove `Pre_f` in the current state. On a normal return, prove `Pre_g` from `Post_f`, the current path condition and facts and permissions preserved across `f`. Do not add `Pre_g` to `f`'s public precondition: another caller may use `f` alone.

== Proof maintenance <pipeline-replay>

*Add — reuse rule.* Recheck a changed body. Keep an unchanged caller's proof only if its assumptions still hold: all previous calls remain valid and all promised results, heap effects, permissions and termination guarantees still follow. Track callback contracts, model definitions used in proofs, dispatch conformance and trusted dependencies. If compatibility cannot be proved, recheck affected callers. Retaining an old hint is not retaining a proof.

*Without:* the new body can verify while rejecting an old caller. *With:* verify `{Pre_old} call new {Post_old}` separately from the changed body. A stronger result may pass this check; an input requirement that excludes a previously legal call does not.

== Evaluation

*Add — comparison.* *Without:* one verified repair cannot show whether the previous contract helped. *With:* run each edit twice, with and without that contract. Fix requirements, tools and budget; compare verified repairs, interventions, caller proofs rechecked and cost. Weakening requirements or adding trust does not count as repair.

*Add — library-independence check.* *Without:* dispatch over a fixed list of implementations proves nothing about a new implementation. *With:* add a user-defined subtype satisfying the same abstract contract and verify an unchanged base-typed client without modifying the verifier. For language constructs that invoke this protocol, preserve call order, stopping conditions and early exits; do not assume purity or termination.

*Evidence boundary.* Native runs and hand-written verification models test individual rules, not a general frontend or library independence. #link("http://thesis.pc.l/research-classified-cursor.html")[Worked FormalCangjie contract and annotated Viper translation]. #link("http://thesis.pc.l/research-stdlib.html")[Other library examples and trial evidence].

*Unchanged-library acceptance.* For a pinned build, enumerate members (including extensions), reachable bodies and primitive dependencies. Count a member as body-verified only when its original typed operations and call targets survive annotation erasure, its public contract covers the intended exception-free domain, and every safety and normal-return obligation is proved. A narrower domain is not a successful repair. Publish unresolved members and versioned assumptions separately. #link("http://thesis.pc.l/research-stdlib.html#unchanged")[Annotation-only examples and the alternative of specifying exceptional exits].
