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
    These are recommendations, not accepted language changes. The scope is the
    existing Cangjie subset. “Needed” below means a capability needed for the
    stated kind of proof, not necessarily a new keyword or an agent-editable
    statement. A translator can generate some of it. No finite list guarantees
    that every true contract will be proved automatically.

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
    These are useful for data-structure contracts, but a small scalar example
    does not require every collection type or every quantifier form.

    *Termination is a separate requirement for logical definitions.*
    Viper's documentation explicitly shows that a nonterminating recursive
    logical function can introduce a contradiction when termination is not
    checked. Prusti's pure-function guide leaves termination to the user and
    warns of the same problem. That default is not suitable for unrestricted
    agent-generated definitions. A safe starting point is nonrecursive defined
    helpers; recursive helpers need a checked decreasing measure or another
    sound well-founded rule. This does not require executable functions to
    terminate and does not reopen R1.10.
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

    *6. What can stay out of the initial language?*
    Do not copy the whole Viper language into FormalCangjie. Raw `inhale`,
    `assume`, arbitrary axioms, unchecked bodyless proof helpers, and changes to
    trusted declarations must not become agent repair actions. The backend may
    use assumptions justified by verified contracts and translation rules;
    that is different from letting the agent choose them.

    General ghost variables, ghost loops, lemma procedures, manual quantifier
    triggers, and Viper magic wands are not all required just because Viper or a
    frontend supports them. Add a feature when a target proof needs it and its
    checking rule is clear. Triggers guide quantifier instantiation; they are
    not additional truths. Borrow-expiry machinery from Rust is not a default
    requirement for ordinary Cangjie references.

    The existing agent edit list does not include declaring predicates, defining
    pure helpers, inserting fold/unfold commands, or adding ghost programs.
    Research does not silently authorize those actions. Predicates and helpers
    can initially be user/translator-owned, and fold/unfold steps can be
    generated. If manual proof repair needs those actions, extending the
    allowed structural edits requires an explicit design decision.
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

    *Proposed next step.*
    Define the contract-expression language first: return/old values, arithmetic
    meaning, and heap access. Then define predicate/class-invariant rules and
    the value/reference representation. Use small examples to drive the rules:
    a wrapping counter, two aliases to one object, a struct containing a class
    reference, a linked-list update, an enum match, and an interface call.
    Separate logical helper termination from executable recursion throughout.
    This extends the language design without asking again whether the
    translator is trusted or how an entire run is accepted.
  ]
  #answer[]
]
