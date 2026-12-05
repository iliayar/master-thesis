= Cangjie verification with LLM agents

The developer specifies what the program must do. The LLM supplies the proof. The thesis asks whether, after a source change, the agent can repair that proof without making the developer rewrite proofs of callers whose guarantees have not changed.

== Scope and guarantee

The unit of verification is a sequential Cangjie package. The subset includes bounded integers, booleans, structs, enums, classes, direct interface implementations, functions, branches and loops. Verification must preserve the program's behavior, including the distinction between arithmetic that wraps and arithmetic that can fail. Concurrency, exception handling and verification of the full standard library are outside the claim.

For inputs satisfying a function's precondition, verification establishes that the modeled operations are safe and that the postcondition holds if the function returns. It does not establish that the function terminates. The result depends on the translations, verifier and explicitly trusted assumptions. An unsupported package may be rejected or its contract explicitly trusted by the developer; it is not reported as verified.

== What the agent may change

FormalCangjie is a typed representation of Cangjie with a separate proof layer. The translator preserves the executable program and the developer's requirements. The agent may add assertions, loop invariants, proved lemmas and contracts for private helpers that have no developer contract. Every caller must establish any new helper precondition. The agent cannot change a requirement, redefine what it means, add an axiom or skip a check.

Viper checks the result. If a proof fails, the agent receives the failed obligation and can revise its proof. A revision is accepted only when every required body and proof obligation is accounted for. A timeout or an incomplete translation leaves the revision unverified.

== What contracts must express <language-trial>

A contract describes the result of a call and how it changes the state visible to its caller. Permissions say which state the caller and callee may read or modify. They do not say what change is correct. For example, an operation that replaces one element of a collection needs permission to write, but its contract must also say that the other elements keep their values. That requirement should not depend on how the collection is stored.

FormalCangjie therefore lets a contract refer to a checked, read-only view of an object's abstract value before and after a call. The class defines the view; clients can use it without inspecting private fields. Constructors establish the class invariant, and public methods restore it before returning or calling code that requires it. Interface implementations must establish the guarantees visible through the interface.

Loop invariants describe what holds on each actual entry to the loop body. Lemmas justify reusable proof steps. Unlike executable functions, proof computations must terminate and must not change executable behavior.

== When a caller proof survives an edit <pipeline-replay>

Recheck the changed implementation. An unchanged caller can keep its proof if the guarantees it used and its other assumptions still hold. When a contract changes, check whether it still accepts every previously permitted call and preserves every promised result, state change and permission. If that cannot be established, recheck the affected callers. Proof hints may be tried again; they are not evidence that the revised program is correct.

== Evaluation

Compare repair with and without access to the changed function's previous contract. Keep the current requirements, tools and repair budget fixed. Measure how often a valid edit is verified without human proof work, how many caller proofs need revision and what the repair costs. Count failures and check that incorrect edits are rejected. A weaker requirement or a newly trusted assumption is not a successful repair. Lower maintenance cost is the hypothesis, not a result.

#link("http://thesis.pc.l/research.html")[Research notes and design alternatives]
