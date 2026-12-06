// typst compile --root . --features html --pretty webapp/publish-classified-cursor.typ webapp/research-classified-cursor.html
#show heading.where(level: 1): it => html.h1(it.body)
#show heading.where(level: 2): it => html.h2(it.body)
#let cj = read("/research/stdlib/classified-cursor.cj").trim(at: end).split("\n")
#let cited-line(line) = {
  let pos = 0
  for ref in line.matches(regex("CJ:([0-9]+)(?:-[0-9]+)?")) {
    line.slice(pos, ref.start)
    html.a(href: "#cj-" + ref.captures.first(), ref.text)
    pos = ref.end
  }
  line.slice(pos)
}
#html.html(lang: "en")[
  #html.head[
    #html.meta(charset: "utf-8")
    #html.meta(name: "viewport", content: "width=device-width, initial-scale=1")
    #html.title[Classified cursors: an infinite generator and a forwarding wrapper · FormalCangjie]
    #html.link(rel: "stylesheet", href: "/style.css")
  ]
  #html.body[
    #html.a(class: "skip-link", href: "#main-content")[Skip to research]
    #html.nav(class: ("tabs", "research-nav"), aria-label: "Workspace")[
      #html.a(class: "tab", href: "/")[Workspace]
      #html.a(class: "tab", href: "/research.html")[Research]
    ]
    #html.main(id: "main-content", class: "research-main", tabindex: -1)[
      #html.article(class: "research-article")[
        #html.header(class: "research-intro")[
          #html.p(class: "eyebrow")[Worked example · standard library]
          = Can this cursor be drained?
          `isInfinite()` answers without polling. A verified client can drain a cursor that answers `false`, or take a bounded prefix from one that answers `true`. A forwarding wrapper can give the same guarantees without knowing the element type or how the cursor represents its position.

          #html.nav(aria-label: "In this note")[#html.a(href: "#contract")[What the answer guarantees] · #html.a(href: "#source")[FormalCangjie listing] · #html.a(href: "#lowering")[Viper listing and proof boundary]]
        ]
        #html.section(id: "contract")[
          == What the answer guarantees
          `Finite(n)` is an upper bound, not an exact size. Every `Some` strictly decreases a nonnegative mathematical integer; from `Finite(0)` the next poll must return `None`. Starting at `Finite(n)`, at most `n` successful polls precede that first `None`. A `None` need not spend any bound: it establishes `done` instead. Polling a done cursor must return `None` and establish `done` again. `Infinite` requires every poll to yield and leave the cursor infinite, not every yielded value to be distinct. These claims concern successive valid calls on the same exclusively held cursor.

          `@Terminates` is a separate obligation: one query or poll must return. A lazy filter that searches forever for its next match cannot implement this contract merely because its input is infinite. An ordinary SDK `Iterator<T>` need not support classification at all.
        ]
        #html.section(id: "source")[
          == FormalCangjie listing
          This is proposed contract syntax, not native SDK annotations. `@Given` binds an erased input; `@Predicate` packages permissions; `@Ghost` functions are total, heap-independent value functions here. `Q` and its operations are selected once per implementation. Only `isInfinite()` and `next()` are executable members of `ClassifiedCursor`. The #html.a(href: "https://github.com/cangjielanguage/cangjie_runtime/blob/1e426a3198a4d37d28bb9db5bf7a3217b6e9a5ef/stdlib/libs/std/core/iterator.cj#L14-L35")[SDK's `Iterable.iterator()`] is a separate obligation: the inherited body returns `this` without reading a field. Its result has static type `Iterator<T>` and aliases the existing cursor. Its identity postcondition and the frame rule preserve the one permission; obtaining the reference does not mint a second cursor or add a classifier to the SDK type.

          #html.pre(html.code(cj.enumerate().map(((i, line)) => html.span(id: "cj-" + str(i + 1), line)).join("\n")))
        ]
        #html.section(id: "lowering")[
          == Viper listing and proof boundary
          For `RandomNumbers`, the successor witness is the *updated* seed. The seed occupies `0` through `4294967295`; its runtime update wraps modulo `4294967296`. The corresponding mathematical expression has no intermediate overflow. Returning `Some` of that successor proves the concrete transition and the infinite-case law even when the seed repeats.

          `Forward` transfers the inner permission at construction. Opening the wrapper supplies exactly the permission demanded by the delegated call. Close it at the *same* state after a query, or at the inner call's *returned* state after a poll. Since the wrapper's three ghost functions select the inner definitions, the inner postcondition establishes every outer law, including exhaustion. Two aliases to the inner reference cannot poll it independently.

          This is a hand translation. Check a concrete implementation from the interface precondition: its private precondition must hold at the call and its private postcondition must imply every interface guarantee on return. The generic wrapper uses the selected inner implementation's contract, including per-call termination; it does not prove that an arbitrary SDK cursor conforms. The obligations below concern the encoded methods, not a FormalCangjie compiler or a proof of the SDK as a whole. See also the #html.a(href: "/research-stdlib.html#iterators")[ordinary iterator protocol], which does not promise a terminating poll.

          *Reproduce:* the listing below is `experiments/stdlib/classified-cursor.vpr`. Run it with the installed ViperServer's Silicon backend (`JAVA_TOOL_OPTIONS=-Xss32m` for the verifier JVM). The two bodyless target methods are the generic proof's premises, not successful proofs of an unknown target. The concrete generator's conformance methods use its checked bodies instead.

          Select a `CJ:` reference in a Viper comment to jump to the FormalCangjie construct it translates.

          #html.pre(html.code(read("/experiments/stdlib/classified-cursor.vpr").trim(at: end).split("\n").map(cited-line).join("\n")))
        ]
      ]
    ]
  ]
]
