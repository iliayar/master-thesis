#let history(options, answer, followup) = [
  *Which semantic differences must the Viper encoding account for?*
  Viper's mathematical integers do not automatically model bounded Cangjie
  integer operations. For example, proving that increment increases a value
  requires accounting for the source type's boundary behavior. State the
  relationship between source executions and Viper executions, including
  numeric operations, struct updates, control flow, and failures admitted by
  R1.6. Which obligations establish this relationship, and which parts remain
  trusted? Unsupported semantics should not be justified by textual similarity.
  #followup[
    *Duplicate requirements removed; concrete encoding rules remain open.*
    The Overview already makes both translations trusted and excludes formal
    proofs of their correctness. R1.4/R1.6 settle integer widths and wrapping;
    R1.10 settles operation-safety checks and the absence of termination checks.
    These decisions do not need another answer here.

    The remaining question is how those choices are represented in Viper.
    For example, ordinary addition on Viper integers does not wrap at the
    Cangjie type's boundary. “Almost as is” does not yet describe that encoding.
    When designing the translation rules, show how supported operations,
    struct copying, references, and control flow implement the chosen semantics.
    This asks for concrete rules and their explanation, not a formal proof of
    the translator or a new decision about its trusted status.
    Contract protection stays settled in R1.8/R1.9; whole-run acceptance is R1.13.

    *Research — what verification constructs does FormalCangjie need?*
    These are recommendations, not accepted language changes. The author clarified
    that “needed” means support for general proofs in the chosen verification
    logic, not merely enough features for selected examples. The first pass used
    the narrower meaning; its minimal-feature recommendation is withdrawn.
    The second pass below separates expressing properties, expressing proofs,
    and finding proofs automatically. A capability may be generated or encoded
    rather than exposed as a keyword, but omitting it needs a justification.

    *What the comparable tools provide.*
    - *Gobra:* contracts, old values, explicit field permissions, recursive
      predicates with fold/unfold operations, pure functions, quantifiers, and
      mathematical collections. It separates copied struct values from shared
      heap storage, using mathematical tuples for the former. Its interface
      proofs check that an implementation meets the interface contract; simple
      adapters can be inferred, but the tutorial describes limits when predicate
      manipulation is needed.
      Sources: #link("https://github.com/viperproject/gobra/blob/master/docs/tutorial.md")[
        Gobra tutorial
      ]; #link("https://arxiv.org/abs/2105.13840")[Gobra paper, sections 2–3];
      #link("https://github.com/viperproject/gobra/blob/4a7186bf2fcdbf47ab3e8790b9b98a39de31c8e8/src/main/scala/viper/gobra/translator/encodings/structs/StructEncoding.scala")[
        pinned struct encoding
      ].
    - *Nagini:* `Requires`, `Ensures`, `Invariant`, `Assert`, `Old`, `Result`,
      permission assertions, predicates, pure functions, quantifiers, and
      mathematical collections. Its published constructor example initializes
      fields and folds a predicate before returning it to the caller. These are
      useful examples for class contracts, not a requirement to adopt Python's
      dynamic-field creation, inheritance, or exception features.
      Sources: #link("https://pm.inf.ethz.ch/publications/EilersMueller18.pdf")[
        Nagini paper, pages 3–5
      ]; #link("https://github.com/marcoeilers/nagini/wiki")[
        specification reference
      ]; #link("https://github.com/marcoeilers/nagini/blob/41acfee97cc32d262636dd4b66cfca5a895b788f/tests/functional/verification/examples/iap_bst.py")[
        pinned tree example with construction and predicate operations
      ].
    - *Prusti:* obtains ownership and framing information from Rust's type
      system, so users can focus on functional contracts instead of writing
      all heap permissions. It also uses logical snapshots for structured
      values. This is evidence that backend permissions need not all be exposed,
      not that the same inference works for ordinary Cangjie class references.
      Cangjie cannot be assumed to supply Rust's ownership guarantees.
      Sources: #link("https://www.pm.inf.ethz.ch/research/prusti.html")[
        Prusti project and ownership-based approach
      ]; #link("https://prusti.github.io/prusti/dev-guide/encoding/types-snap.html")[
        snapshot encoding
      ].

    These sources describe different releases and research stages. Source
    examples were read, not executed. Gobra's Go and Nagini's Python arithmetic
    examples are not evidence for Cangjie wrapping semantics. Prusti's README
    describes overflow checks by default and unbounded integers when disabled,
    not our required wrapping policy:
    #link("https://github.com/prusti/prusti/blob/main/README.md")[Prusti README].

    *1. A language for contract expressions.*
    Preconditions, postconditions, assertions, and loop invariants are already
    planned. They need expressions for Boolean logic, values, fields, the
    returned value, and values from before a call. An `old(e)`-style expression
    lets a postcondition say how a field changed instead of only stating its
    final value. Both the expression and its reads must be well-defined:
    division needs a nonzero divisor; heap reads need access permission.
    Viper checks these conditions even inside specifications.

    Distinguish machine arithmetic from mathematical arithmetic in contracts.
    A proposed mathematical integer type and an explicit conversion from source
    integers would let a user state bounds or counts without accidental wrapping.
    Source-typed expressions must still follow the selected wrapping policy.
    This distinction is a proposal for the specification language, not a change
    to executable Cangjie arithmetic.
    Quantifiers over a source integer type must range over that type's values,
    not all Viper integers without a range restriction.

    Be precise about old values: Viper's `old` changes the heap state used for
    evaluation, but does not rewind local variables. A FormalCangjie construct
    that also captures mutable locals needs saved values in the translation.
    Remembering a reference is not the same as remembering its earlier fields.
    Sources: #link("https://viper.ethz.ch/tutorial/permissions-self-framing.html")[
      Viper assertion checks
    ]; #link("https://viper.ethz.ch/tutorial/permissions-exclusive.html")[
      permissions and old values
    ]; #link("https://viper.ethz.ch/tutorial/print.html#integer-expressions")[
      Viper integer expressions
    ].

    *2. Read/write access and what a call may change.*
    For the native Viper heap model, contracts and loop invariants need to carry
    access permissions as well as facts about values. A permission describes
    which object fields a proof may read or write. It also lets the verifier
    retain facts about fields a call cannot change; this is called framing.
    The capability is needed for mutable classes and references inside structs,
    even without concurrency.

    Viper uses `acc(x.f, p)`: a positive fraction permits reading, and full
    permission permits writing. Method preconditions transfer permissions to the
    callee; postconditions return the promised permissions. A permission is not
    a Boolean fact that may be copied without limit.
    FormalCangjie can expose such assertions, offer a higher-level read/write
    footprint, or infer them with checked rules. It need not expose Viper syntax.
    A different heap encoding is possible, but still needs rules for effects
    and aliases.

    *Important for the existing public-contract rule:* automatically requiring
    full permission to both `x.f` and `y.f` also requires that `x` and `y` are
    different objects. Adding that requirement is not harmless bookkeeping
    when the original function permits aliases. Generated access requirements
    must not silently narrow a protected public or user contract. Copying a
    reference must not create another full permission to the same field.
    Sources: #link("https://viper.ethz.ch/tutorial/permissions.html")[
      Viper permissions and framing
    ]; #link("https://viper.ethz.ch/tutorial/permissions-exclusive.html")[
      exclusive permissions and non-aliasing
    ].

    *3. Named heap predicates and class invariants.*
    A resource predicate groups field permissions and facts into a named
    assertion. A recursive predicate can describe a linked list of unknown
    length. This is more than a Boolean helper: its permissions cannot simply
    be duplicated. If FormalCangjie uses predicates, the translation needs
    operations to open a predicate into its fields and to close it again.
    Viper calls these `unfold` and `fold`. They exchange existing resources;
    they do not grant an arbitrary assumption.

    Class invariants need a rule for when they must hold. A possible design is
    to establish the invariant after construction, open it while updating owned
    fields, and restore it before returning or passing the object to a call that
    requires the invariant. Do not assume it during unfinished initialization
    or while it is temporarily broken. This is a design proposal, not a claim
    that Viper automatically provides source-language class invariants.

    Recursive list/tree predicates are not a complete model of arbitrary shared
    or cyclic graphs. Viper also has quantified permissions: permissions for a
    set of objects described by a formula. The admitted class semantics must not
    silently become an acyclic ownership-tree restriction. Supporting more
    general heaps needs an appropriate predicate, quantified footprint, or
    another sound representation.
    Sources: #link("https://viper.ethz.ch/tutorial/predicates.html")[
      Viper predicates, folding, and linked-list examples
    ]; #link("https://viper.ethz.ch/tutorial/quantified-permissions.html")[
      permissions for sets of heap locations
    ].

    *4. Pure helpers and mathematical models.*
    Pure specification functions name expressions such as the logical contents
    of a list. They must not change executable state, and their heap reads need
    permissions. Logical sequences, sets, or maps let contracts describe those
    contents without adding executable collection types to the Cangjie subset.
    Quantifiers express properties such as “every element meets this condition”.
    General proof support needs quantification and user-defined mathematical
    models, or documented encodings with the same proof capability. A fixed
    collection of predefined properties is not an adequate replacement.

    *Termination is a separate requirement for logical definitions.*
    Viper's documentation explicitly shows that a nonterminating recursive
    logical function can introduce a contradiction when termination is not
    checked. Prusti's pure-function guide leaves termination to the user and
    warns of the same problem. That default is not suitable for unrestricted
    agent-generated definitions. General proof support should include recursive
    definitions and induction with a checked decreasing measure or another
    sound well-founded rule; restricting all helpers to nonrecursive definitions
    was only a first-pass simplification, not the clarified target.
    Executable functions still need not terminate; R1.10 is unchanged.
    Sources: #link("https://viper.ethz.ch/tutorial/functions.html")[
      Viper functions and the nontermination counterexample
    ]; #link("https://prusti.github.io/prusti/user-guide/verify/pure.html")[
      Prusti pure-function termination warning
    ]; #link("https://viper.ethz.ch/tutorial/print.html#built-in-types")[
      Viper mathematical collections
    ].

    *5. Generated operations, not extra agent powers.*
    The translation needs typed arithmetic and conversions, object allocation
    and initialization, field access/update, value copying, enum construction
    and matching, and calls with the correct receiver and dispatch.
    FormalCangjie may retain the source forms or use simpler internal operations.
    These are representations of the executable program, not proof edits.

    For integers, width and signedness must remain available. Wrapping applies
    to operations and conversions covered by the source policy. For example,
    adding one to `Int32`'s maximum gives its minimum under wrapping, not a
    larger mathematical integer and not an overflow-freedom proof obligation.
    Division/remainder, negative operands, and signed division overflow need
    explicit rules; source operators must not be mapped by spelling alone.
    Safety obligations such as nonzero divisors remain protected.

    Structs and enums need a value representation; class references need identity
    and heap state. A copied struct retains references to the same class
    objects. Prusti's snapshot encoding is a useful example of representing
    structured values with Viper domains, constructors, and generated axioms.
    It is not a reason to replace Cangjie reference identity with deep copying.
    Its developer page also marks its enum account as not fully implemented;
    use it as an encoding example, not evidence of complete current support.

    Viper allocation supplies a fresh reference and field permissions, not the
    source constructor's completed invariant. The translator must represent
    actual initialization. Viper has no source classes: generated field/type
    information and call rules must preserve which operations are valid.
    Source enum variants and matches must not gain impossible cases from a loose
    encoding. Any domain axioms used here remain translator-owned.
    Sources: #link("https://docs.cangjie-lang.cn/en/docs/1.0.0/user_manual/source_en/reflect_and_annotation/anno.html")[
      Cangjie overflow and conversion policies
    ]; #link("https://prusti.github.io/prusti/dev-guide/encoding/types-snap.html")[
      Prusti snapshots, structs, and enums
    ]; #link("https://viper.ethz.ch/tutorial/print.html#assignments")[
      Viper allocation and calls
    ]; #link("https://viper.ethz.ch/tutorial/print.html#fields")[
      Viper fields
    ].

    Interfaces still need a checked connection between their contracts and each
    implementation, even without class inheritance. An implementation must
    accept calls allowed by the interface and establish its promised results
    and returned permissions. Gobra uses abstract predicates to describe an
    interface's hidden fields and checks implementation proofs. FormalCangjie
    can generate these obligations from explicit implementation declarations;
    it need not add Gobra's proof-block syntax or assume refinement as an axiom.
    Source: #link("https://github.com/viperproject/gobra/blob/master/docs/tutorial.md#interfaces")[
      Gobra interface contracts and implementation proofs
    ].

    *6. Proof-language features versus unsafe shortcuts.*
    Do not copy the whole Viper language into FormalCangjie. Raw `inhale`,
    `assume`, arbitrary axioms, unchecked bodyless proof helpers, and changes to
    trusted declarations must not become agent repair actions. The backend may
    use assumptions justified by verified contracts and translation rules;
    that is different from letting the agent choose them.

    Ghost state, lemma procedures, quantifier proof steps, and heap-resource
    operations must now be assessed by the proof methods they support, not by
    whether small examples happen to need them. A separate keyword can be
    omitted if another checked construct provides the same capability.
    Triggers guide quantifier instantiation; they are not additional truths.
    Rust-specific borrow-expiry syntax is not a default Cangjie requirement,
    but general heap-resource proofs need their own account below.

    The existing agent edit list does not include declaring predicates, defining
    pure helpers, inserting fold/unfold commands, or adding ghost programs.
    Research does not silently authorize those actions. The recommendation is
    now a checked proof layer that can express them, not reliance on complete
    automatic insertion or user-written proofs. Extending the allowed structural
    edits still needs a recorded language decision; protecting executable code
    and user/translator requirements remains unchanged.
    Protect helper definitions used by user/translator contracts too. Otherwise,
    changing a predicate's meaning could weaken a protected contract without
    changing its text. Any future erasable proof procedures also need checked
    termination and restrictions on effects; a procedure that proves `false`
    only by never returning cannot be erased and used as a proof of `false`.
    Nagini documents an unchecked `Decreases(None)` option, and Gobra has
    termination-check escape hatches; those must not become agent permissions.
    Sources: #link("https://github.com/marcoeilers/nagini/wiki#pure-functions")[
      Nagini pure functions and termination
    ]; #link("https://github.com/marcoeilers/nagini/wiki#rules-for-ghost-code")[
      Nagini ghost restrictions
    ]; #link("https://github.com/viperproject/gobra/blob/4a7186bf2fcdbf47ab3e8790b9b98a39de31c8e8/src/main/scala/viper/gobra/frontend/info/implementation/typing/TerminationTyping.scala")[
      Gobra termination checking
    ].

    *Second pass — general proof support.*
    The target is to express properties and proofs within a stated logic without
    limiting the author or agent to a fixed set of proof patterns. This is not
    a promise to prove every statement true of the intended program model.
    There are three separate questions:
    + Can the specification language state the property?
    + Can the proof language express a derivation using the selected proof rules?
    + Can the backend check the resulting obligations, and can the agent find
      the proof? SMT heuristics and LLM search do not guarantee success.

    *What relative completeness does, and does not, say.*
    Classical Hoare-logic relative completeness assumes an assertion language
    rich enough to express the required program-state properties, plus access
    to all true assertions of that language. It shows that the program proof
    rules do not lose proofs under those assumptions. It does not supply an
    effective arithmetic oracle, and it does not prove a particular Viper
    frontend or SMT implementation complete.
    “Every valid first-order formula over all models” must also be distinguished
    from “every arithmetic statement true in the intended standard integers”.
    A complete first-order proof calculus is not a complete effective theory of
    the latter. Fixed-width values alone do not make a model with unbounded
    heap growth or recursion a finite-state system.
    Sources: #link("https://www.cs.cornell.edu/courses/cs6110/2014sp/Lectures/lec17.pdf")[
      Hoare logic and relative completeness, sections 3–4
    ]; #link("https://www.cs.toronto.edu/~sacook/homepage/soundness.pdf")[
      Cook's original 1978 paper
    ] and its #link("https://www.cs.toronto.edu/~sacook/homepage/correction.pdf")[
      1981 correction to the completeness theorem
    ]. The original result concerns its own language and assumptions, not our
    classes, permissions, or translation.

    *Why assertions and executable-loop invariants are not enough evidence.*
    In an expressive Hoare calculus with an oracle for assertion truths,
    annotations can suffice. Our actual backend is not that oracle.
    Adding more assertions is useful for finite intermediate steps, but does
    not by itself provide a way to express arbitrary induction, retain erased
    history, choose witnesses, or transform recursive heap predicates.
    A non-public executable helper is not a substitute for a new proof lemma:
    creating and calling it would change protected executable code.

    *Recommendation: a checked proof layer.*
    Proof-only declarations and blocks should be separate from executable code.
    Their steps must reduce to checked rules, not to agent-chosen assumptions.
    This is a broader proposal than the current edit list, not an implementation
    or an accepted expansion of that list. The following capabilities need an
    explicit representation or a justified equivalent:

    + *Logical definitions and models.* For example, encode `Vec A n` as a
      sequence `xs` with `|xs| == n`. The length relation becomes a caller
      obligation on input and a callee obligation on output. Omitting it from
      a return contract loses the fact at every modular call. An ADT describes
      constructor values; a Viper function can compute a logical model; a
      resource predicate packages heap permissions. These representations have
      different elimination operations: variant tests, function expansion, or
      `unfold`. None supplies general indexed inductive families by itself.
    + *Local proof steps.* A branch splits the verification conditions. An
      intermediate assertion is a goal at that point and a fact for subsequent
      goals. A separate ghost lemma can hide the intermediate reasoning from
      callers, which use its postcondition rather than its body.
    + *Quantifier reasoning.* A parameterized lemma call gives a particular
      instance; using a quantified hypothesis through SMT instead depends on
      which terms match its triggers. A ghost witness can make the intended
      instance explicit. Viper's pure existential cannot directly package
      a reference with an owned field; see the resource limits below.
    + *Lemmas and induction.* Declare proof helpers with checked bodies and
      invoke their proved contracts. Recursive lemma calls require a checked
      decreasing measure or another sound induction rule. Ghost proof loops
      likewise need invariants and termination. This is how a finite proof
      handles structures of arbitrary size without a fixed unfolding limit.
    + *Ghost values and history.* Save earlier values and maintain proof-only
      state, such as a sequence of visited nodes or a counter of completed steps.
      Ghost data may depend on real data, but cannot influence real assignments,
      branches, returns, or observable effects. Saving a reference does not
      snapshot its reachable fields. Histories need defined initialization and
      updates linked to the executable steps.
    + *Heap proofs.* Field permissions, recursive resource predicates, checked
      fold/unfold, and quantified footprints for sharing or non-tree structures.
      Concrete resource operations and their limits are part of the target
      logic; a list-shaped predicate is not a universal heap model.
    + *Proof guidance.* Expose checked intermediate facts and controlled
      unfolding; support quantifier-instantiation guidance where needed.
      Calculation chains or a special `assert by` syntax can be shorthand
      for smaller proof steps. They need not be separate logical primitives.

    *Where the induction hypothesis enters the verification condition.*
    A recursive lemma for `len(append(a, b)) == len(a) + len(b)` can match on
    `a` and call itself on the tail `t`. The call generates a decrease goal;
    its instantiated postcondition supplies the induction hypothesis about
    `append(t, b)`. The remaining equality needs the constructor equations
    exposed to the solver, not further recursive calls. For a heap-list
    representation, the call may also need the tail resource obtained by
    opening the head predicate. The web research includes the
    #link("http://thesis.pc.l/research-r1-12.html#proof-example")[proof sketch].

    *Safety conditions stay mandatory.*
    Proof procedures must terminate and preserve executable state. Recursive
    lemma cycles cannot justify one another without an induction argument.
    Every helper body and every use must be checked; no bodyless trusted lemma,
    unchecked termination annotation, arbitrary axiom, or raw `assume` is an
    agent action. Folding may rearrange owned resources, but cannot manufacture
    access or erase obligations. Definitions reached from protected requirements
    stay protected too. Any broader ghost features require corresponding
    noninterference rules; proving a source property by changing the source
    or its assumptions is still forbidden.

    *Proofs remain distinct from solver automation.*
    Dafny documents both step-by-step lemma proofs and incomplete solver
    heuristics for nonlinear arithmetic and quantifiers. Why3 exposes goal
    transformations and proof-assistant integration rather than promising every
    goal is solved by SMT. A language rich enough to describe a proof does not
    guarantee its translation is accepted by every backend configuration.
    Proof-assistant or certificate support would be a separate architecture
    choice, not an assumed fallback added by this research.
    Sources: #link("https://dafny.org/dafny/VerificationOptimization/VerificationOptimization")[
      Dafny proof decomposition and automation limits
    ]; #link("https://why3.org/doc/starting.html")[
      Why3 transformations and interactive proofs
    ]; #link("http://thesis.pc.l/assets/10.1007@s10703-016-0243-x.pdf")[
      The Spirit of Ghost Code, sections 1–2 and 5
    ].

    *Concrete precedents from proof-oriented languages.*
    Dafny's lemma tutorial first uses a ghost loop to prove a fact over a
    variable-length interval, then a recursive lemma for distributivity of a
    recursively defined sequence-count function over concatenation. The tutorial
    explains why a few automatic unfoldings do not replace that induction.
    This is evidence for the proof method, not a permanent fixed limit of every
    solver version. Existing executable-loop invariants already use induction;
    the missing capability is independent auxiliary induction when no suitable
    executable loop supplies it.
    #link("https://dafny.org/latest/OnlineTutorial/Lemmas")[
      Dafny worked lemma examples
    ].

    Dafny has explicit universal-proof statements, checked witness selection,
    local `assert by` proofs, and calculation chains. Its lemma bodies cannot
    mutate state or allocate objects; other ghost methods may update ghost state.
    Recursive lemmas and ghost methods cannot use the executable-code
    `decreases *` escape. The unchecked witness form `:| assume` is likewise
    not an acceptable agent operation.
    Sources: #link("https://dafny.org/latest/DafnyRef/DafnyRef.html#sec-lemmas")[
      lemmas
    ]; #link("https://dafny.org/latest/DafnyRef/DafnyRef.html#sec-forall-statement")[
      universal proofs
    ]; #link("https://dafny.org/latest/DafnyRef/DafnyRef.html#855-such-that-assignment")[
      witness existence checks
    ]; #link("https://dafny.org/latest/DafnyRef/DafnyRef.html#sec-decreases-clause")[
      termination rules
    ]; #link("https://dafny.org/latest/DafnyRef/DafnyRef.html#sec-calc-statement")[
      checked calculations
    ].

    Why3's `let lemma` proves a lemma using a pure terminating program; recursion
    expresses induction. Its proof transformations can instead introduce
    arbitrary values, split goals, supply existential witnesses, or perform
    structural induction. Its `any` expression checks that a satisfying value
    exists; a trusted `val` declaration is not the same checked operation.
    Thus general proof support need not mean copying every feature of a
    general-purpose ghost programming language. A smaller explicit proof
    calculus may provide the same selected rules.
    Sources: #link("https://why3.org/doc/vcgen.html#lemma-functions")[
      Why3 lemma functions
    ]; #link("https://why3.org/doc/syntaxref.html#the-any-expression")[
      checked choice
    ]; #link("https://why3.org/doc/technical.html#why3:transform-induction_ty_lex")[
      structural induction
    ]; #link("https://why3.org/doc/technical.html#why3:transform-exists")[
      witness proof step
    ].

    *Viper-specific coverage gaps must remain explicit.*
    + *Existential resource assertions.* Viper permits resource assertions under
      `forall`, but not directly under `exists`. For example, a claim that
      there exists an owned object cannot simply become `exists x :: acc(x.f)`.
      Ghost witness parameters/results or a hidden field can handle particular
      cases; this research does not establish a general encoding. To include
      this part of separation logic, we need such an encoding, not just an
      `exists` keyword.
    + *Quantified footprints and aliases.* The mapping from quantified values to
      field receivers must be injective where permissions are required.
      Quantifying over indices whose elements may alias can violate this rule.
      A set of distinct object identities can describe a shared/cyclic graph's
      owned nodes, with a separate value property describing repeated references.
      Do not add distinctness assumptions to make the proof pass.
    + *Resource-carrying implications.* A magic wand, written `A --* B` in Viper,
      stores resources that can be combined later with `A` to obtain `B`.
      `package` proves this transformation and captures its required resources;
      `apply` consumes the wand and `A` to obtain `B`.
      It is not an ordinary Boolean implication or just a lemma
      `requires A; ensures B`. Viper's traversal example reconstructs a whole
      list from a suffix plus the stored prefix resources. Segment predicates
      and lemmas can replace this particular pattern, but no general elimination
      of wands into ordinary lemmas was established here. If the selected logic
      includes wands, their proof rules or a justified equivalent are required.
    + *Logical functions and termination.* Heap-dependent functions require
      readable footprints; their postconditions cannot contain resource
      assertions. Viper describes method/loop termination checking as
      experimental and does not check function applications inside methods for
      termination through those checks. Merely adding a `decreases` clause to
      a proof method is not a complete erasure-safety rule. The frontend must
      cover called logical functions, nested loops, and recursive call cycles.
    + *Automation.* Trigger selection can miss necessary quantifier instances
      or loop during search. Expose checked instantiations and witnesses rather
      than treating heuristic success as the definition of a legal proof.
      Pure-function read permission rules also differ from method resource
      transfer: do not infer method-style non-aliasing from pure read access.
    Sources: #link("https://viper.ethz.ch/tutorial/quantifiers.html")[
      Viper quantifiers and resource restrictions
    ]; #link("https://viper.ethz.ch/tutorial/print.html#receiver-expressions-and-injectivity")[
      quantified footprint injectivity
    ]; #link("https://viper.ethz.ch/tutorial/magic-wands.html")[
      wand resources and proof operations
    ]; #link("https://viper.ethz.ch/tutorial/functions.html")[
      logical functions and readable footprints
    ]; #link("https://viper.ethz.ch/tutorial/print.html#statement-termination-experimental")[
      statement termination limitations
    ].

    Dardinier et al., #link("https://pm.inf.ethz.ch/publications/DardinierParthasarathyWeeksSummersMuellerArxiv22.pdf")[
      Sound Automation of Magic Wands (CAV 2022)
    ], prove soundness and completeness of a package logic, while documenting
    implementation gaps and limitations of automation. They also identify
    unsoundness in an earlier packaging algorithm. Their theorem is not a
    completeness guarantee for Viper or FormalCangjie. This research does not
    establish which algorithm an installed backend uses.

    *Revised design direction.*
    First state the assertion language, model theories, and proof rules.
    For each rule, identify the FormalCangjie construct and the obligations
    generated for Viper. Include local logical reasoning, definitions,
    quantifiers, induction, history, and the selected heap-resource rules.
    If a rule is omitted, show its encoding or record the expressiveness limit;
    do not label the result “all proofs” in a richer logic.
    Existing examples can expose missing capabilities, but cannot establish
    completeness. A rule-by-rule coverage argument is useful even while the
    translator remains trusted; no formal completeness theorem is claimed here.
    The proposed additional agent actions are fresh, checked proof declarations
    and blocks. Their parameters, results, state, and calls are proof-only;
    erasing them must preserve executable signatures and behavior.
    The author's broader goal is recorded, but the exact calculus and extension
    of the permitted edit list remain design decisions. R1.12 stays open.

    *Class and datatype research — member restrictions and separate proofs.*
    The author asks whether Viper can limit a class's fields and methods,
    whether classes can be verified separately and exposed through domain
    axioms, and what FormalCangjie must retain. This is a research request,
    not acceptance of an encoding or a new permission to introduce axioms.
    The comparison and the Boolean-cell verification result are on the
    #link("http://thesis.pc.l/research-r1-12.html#class-shape")[
      R1.12 research page under class members and separate verification
    ].

    *Member legality, heap access, and call behavior are different checks.*
    Viper has one `Ref` type and globally declared fields; every object has
    every field. Methods are top-level declarations. FormalCangjie must retain
    protected source types, member signatures, visibility, and interface
    implementations, even when methods become functions with receiver arguments.
    Source checking rejects nonexistent or inaccessible members and wrong
    receiver types. Generated unique names avoid collisions, not private access.
    Permissions or resource predicates then limit the locations a call may
    read/write; contracts describe its behavior and returned resources.
    Allocating with `new(Cell_value)` grants only that field's permission,
    but does not make other globally declared fields cease to exist.

    A class-specific domain wrapper around `Ref` is possible, but needs rules
    for reference identity and conversions. The simpler starting proposal is
    typed source references lowered to `Ref`, with an explicit representation
    for interface values where needed. Type tags describe immutable type facts,
    not permission or invariant validity. Viewing an object through an interface
    must preserve aliases. No source-observable absence of unrelated backend
    fields needs to be invented. Class membership does not impose tree ownership.

    *Structs and enums are values, not class heaps.*
    Viper's current ADT plugin supplies constructors, variant tests, and checked
    payload selection, and translates to domains. A single-constructor datatype
    can model a struct; multiple constructors can model enum variants. A stored
    class reference remains a reference when the surrounding value is copied.
    The translation still needs source integer bounds/wrapping, correct source
    equality, initialization, and rules for recursive values and induction.
    A manual domain encoding instead needs constructor/selector laws,
    disjoint variants, injectivity, and source-valid shapes. Arbitrary domain
    values need an exhaustive shape rule or an appropriate validity condition,
    including in source quantifiers. Prusti explicitly omits its struct
    exhaustiveness axiom and marks its enum account incomplete; this cannot
    settle the encoding for our general-proof target. Assess the standard ADT
    translation before writing a new axiom scheme.

    *Separate class checking is supported through method contracts.*
    Viper callers already use contracts rather than method bodies. A class's
    methods can share a resource predicate describing its fields and invariant;
    clients can use that predicate abstractly. Abstract Viper predicates cannot
    be folded/unfolded. Separate client and implementation tasks therefore need
    a controlled correspondence between the exported predicate and its concrete
    definition, not unrelated declarations with matching names.
    Construction establishes the promised state, and each method checks its
    contract. Interface implementations must also meet the interface contract.
    Gobra's implementation proofs provide a concrete precedent: unfold the
    representation predicate, call the implementation, and restore the exported
    predicate. Nagini generates separate behavioral-subtyping obligations.
    Invariants must be restored where required, including before relevant
    callbacks, rather than assumed at every instruction.

    *Domain axioms are not verified method interfaces.*
    Domain functions are total, have no preconditions or bodies, and do not read
    the heap. Domain axioms are global assumptions, not proved obligations.
    A domain function of a reference alone cannot track its mutable field value.
    Use a permission-requiring model function, explicit ghost model value,
    or explicit state argument instead. A domain can describe immutable abstract
    states and mathematical transitions, but each implementation must still
    establish the relation between its concrete heap behavior and that model.
    Turning a conditional method postcondition into a global axiom is not this
    check. An inconsistent axiom can prove `false`; an unsuccessful attempt to
    prove `false` does not establish consistency.

    Generated datatype/type axioms remain trusted translation rules. A
    separately proved mathematical theorem needs a controlled link to its proof
    before any export as an assumption. Prefer contracts and checked lemmas for
    class behavior. User axioms for explicitly unverified experimental
    dependencies remain declared assumptions, not verified class implementations.
    Agent-chosen axioms remain forbidden.

    *Proposed FormalCangjie capabilities:* protected type/member information;
    abstract state predicates and model functions; clear invariant boundaries;
    checked fold/unfold and implementation-adapter proofs; and identified
    imported/exported contracts and definitions. Concrete syntax and task
    boundaries remain open. A weak interface may omit facts needed by clients;
    that does not authorize agent changes to protected contracts.
    Bodyless declarations in client tasks are assumptions there; success must
    account for matching implementation checks and dependencies. Mutually
    recursive executable methods may use contract-based partial correctness,
    but circular nonterminating ghost proofs remain invalid. Proof reuse stays
    R1.2 and whole-run acceptance stays R1.13. R1.12 remains open.

    Sources: #link("https://viper.ethz.ch/tutorial/print.html#fields")[
      Viper fields and top-level methods
    ]; #link("https://viper.ethz.ch/tutorial/print.html#structure-of-viper-programs")[
      modular verification
    ]; #link("https://viper.ethz.ch/tutorial/predicates.html")[
      abstract predicates, allocation, and folding
    ]; #link("https://viper.ethz.ch/tutorial/domains-adt.html")[
      ADT plugin
    ]; #link("https://viper.ethz.ch/tutorial/domains.html")[
      domain restrictions
    ]; #link("https://viper.ethz.ch/tutorial/domains-axiomatising.html#axiom-caused-unsoundness")[
      axiom-caused unsoundness
    ]; #link("https://prusti.github.io/prusti/dev-guide/encoding/types-snap.html")[
      Prusti value encodings and their limits
    ]; #link("https://github.com/viperproject/gobra/blob/master/docs/tutorial.md#interfaces")[
      Gobra interface implementation proofs
    ]; #link("https://pm.inf.ethz.ch/publications/EilersMueller18.pdf")[
      Nagini, sections 2–3
    ]. These sources and examples were read, not run in a local Viper backend.
  ]
  #answer[]
]
