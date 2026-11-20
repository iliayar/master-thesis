#let history(options, answer, followup) = [
  *What is preserved by the first translation, including after LLM edits?*
  “Almost as is” does not state a correctness obligation. Specify how the
  executable meaning and user obligations of Cangjie relate to FormalCangjie,
  and why adding proof constructs cannot change executable behavior. Explain
  what is regenerated or invalidated when source changes so that verification
  cannot silently refer to a stale body or an obligation attached to the wrong
  declaration. This is a translation contract, not a request for implementation.
  #followup[
    *Research references — source preservation and proof maintenance.*
    Saved as background for the author's design decision, not as an answer
    or a change of issue status. The references address different obligations:
    preserving executable behavior, keeping proof-only additions noninterfering,
    and reusing proof work without trusting stale results.

    + *Gobra — annotated Go and a source-oriented verification frontend.*
      #link("https://arxiv.org/abs/2105.13840")[
        Wolf et al., Gobra: Modular Specification and Verification of Go Programs
        (2021)
      ]; #link("https://github.com/viperproject/gobra")[repository];
      #link("https://github.com/viperproject/gobra/blob/master/docs/tutorial.md")[
        tutorial, especially Ghost Code and Total Correctness
      ].
      Relevant for ghost separation, source-level diagnostics, and the distinction
      between executable and verification constructs. The local implementation
      study is `assets/Gobra_Go_to_Viper_Implementation_Guide.pdf`; it is a
      source-inspection report, not a formal correctness proof of Gobra.

    + *Nagini — Python-to-Viper translation and explicit ghost checking.*
      #link("https://pm.inf.ethz.ch/publications/EilersMueller18.pdf")[
        Eilers and Müller, Nagini: A Static Verifier for Python (CAV 2018)
      ]; #link("https://github.com/marcoeilers/nagini")[repository];
      #link("https://github.com/marcoeilers/nagini/wiki")[specification documentation].
      The more detailed #link("https://pm.inf.ethz.ch/publications/Eilers2022.pdf")[
        Eilers dissertation (2022)
      ] is already stored as `assets/Eilers2022.pdf`.
      For proof-only noninterference, read
      #link("https://ethz.ch/content/dam/ethz/special-interest/infk/chair-program-method/pm/documents/Education/Theses/Marco_Principe_BS_Report.pdf")[
        Principe, Enabling Ghost Code in the Nagini Verifier (February 2026)
      ], especially §§1.2.1 and 3.1–3.4: separation of state, preservation of
      control flow, termination of ghost computations, and extraction.
      Its implementation limitations include potentially unsound cases; distinguish
      that thesis implementation from both the original tool and current Nagini.

    + *Why3 / GhostML — formal justification for ghost erasure.*
      #link("http://thesis.pc.l/assets/10.1007@s10703-016-0243-x.pdf")[
        Filliâtre, Gondelman, and Paskevich, The Spirit of Ghost Code
        (Formal Methods in System Design, 2016)
      ] (saved PDF; #link("https://doi.org/10.1007/s10703-016-0243-x")[publisher / DOI]).
      Local file: `assets/10.1007@s10703-016-0243-x.pdf`.
      A type-and-effect system enforces noninterference, and erasure safety is
      proved using bisimulation. This is a formal result for the paper's
      language, not a proof of an entire production verifier. Executable
      divergence may be allowed while proof-only computations must not hide
      executable behavior through divergence.

    + *Prusti — reuse compiler-resolved source semantics.*
      #link("https://github.com/prusti/prusti")[repository];
      #link("https://github.com/prusti/prusti/blob/main/docs/dev-guide/src/pipeline/rust.md")[
        Rust compilation stage
      ]; #link("https://github.com/prusti/prusti/blob/main/docs/dev-guide/src/pipeline/prusti.md")[
        MIR-to-verification-IR processing stage
      ].
      Relevant as an architectural alternative: use the compiler's checked,
      resolved representation instead of independently reconstructing source
      semantics. The verification translation remains trusted; availability
      of suitable Cangjie compiler interfaces has not been established here.

    + *Why3 proof sessions — retain work, invalidate results, replay.*
      #link("https://doi.org/10.1007/978-3-642-54108-7_10")[
        Preserving User Proofs across Specification Changes (VSTTE 2013)
      ]; #link("https://usr.lmf.cnrs.fr/~jcf/pub/saarbrucken-5-march-2013.pdf")[
        author presentation on goal checksums and shape matching
      ]; #link("https://why3.org/doc/manpages.html#proof-status")[
        current manual: obsolete and detached proofs
      ]; #link("https://why3.org/doc/manpages.html#the-replay-command")[replay].
      Shape matching helps recover proof attempts; it is not evidence of
      current validity or correct source-contract attachment. Obsolete attempts
      need replay on current tasks. Replay exit code zero means unchanged
      results, not necessarily that all goals are proved.

    + *Boogie / Dafny — dependency-aware verification-result caching.*
      #link("https://pm.inf.ethz.ch/publications/LeinoWuestholz2015.pdf")[
        Leino and Wüstholz, Fine-grained Caching of Verification Results (2015)
      ], §§2–3.
      Separates procedure specifications from implementations and tracks
      verification dependencies. A changed body must re-establish its contract;
      callers depending only on that unchanged contract may retain their proofs.
      Fine-grained conditional reuse is a further optimization, not permission
      for an agent to insert arbitrary assumptions.

    + *Formal frontend soundness — especially relevant to R1.12.*
      #link("https://arxiv.org/abs/2603.20001")[
        Ling, Dardinier, Arlt, and Müller, Sound State Encodings in Translational
        Separation Logic Verifiers (extended-version preprint, March 2026)
      ].
      An Isabelle/HOL framework for source and IVL separation logics with
      different state models, including a backward-satisfiability condition.
      Its encodings are inspired by existing frontends; this is not an
      end-to-end correctness proof of Gobra or Nagini.

    *Suggested use for R1.11.*
    Combine source-preserving translation and checked proof-only separation
    with regeneration from the current author source. Retain old agent
    annotations as repair candidates; reuse established results only when
    their verification dependencies justify it. Neither erasure nor proof
    replay alone protects user-contract ownership or attachment. Those remain
    explicit invariants of the existing structural-edit policy. Detailed Viper
    encodings belong to R1.12 and complete result acceptance to R1.13.
    No mechanized translator proof or general-purpose ghost language is being
    added to the agreed scope.

    *Review decision — closed.*
    The revised translation paragraph explicitly requires preserving the original
    code and its behavior. Read together with the earlier sections, this answers
    the issue: translation correctness is trusted, formal translator proofs are
    outside scope, structural edits protect executable code and user/translator
    contracts, and source changes require regeneration and reproving.
    The reviewer had treated these existing commitments as missing; requiring
    them again here would duplicate R1.8 and R1.9.
    Detailed proof-reuse checks remain under R1.13.
    Exact Cangjie-to-FormalCangjie transformation rules are the next design work,
    not a condition for closing this general preservation question.
  ]
]
