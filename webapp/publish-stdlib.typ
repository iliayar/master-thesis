// typst compile --root . --features html --pretty webapp/publish-stdlib.typ webapp/research-stdlib.html
#show heading.where(level: 1): it => html.h1(it.body)
#show heading.where(level: 2): it => html.h2(it.body)
#show heading.where(level: 3): it => html.h3(it.body)
#html.html(lang: "en")[
  #html.head[
    #html.meta(charset: "utf-8")
    #html.meta(name: "viewport", content: "width=device-width, initial-scale=1")
    #html.title[Functions, iterators and standard-library contracts · FormalCangjie]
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
          #html.p(class: "eyebrow")[Design research · standard library]
          = Functions, iterators and standard-library contracts
          Specify the calls a function value may make observable and the position an iterator may advance. The same rules explain a conditional `Option.map`, an eager list filter and a lazy rune filter; they do not make those operations interchangeable.

          Contract sketches for the public surfaces in Cangjie runtime revision `1e426a3198a4`. Not executable annotations or machine-checked library proofs. The original thesis plan is unchanged.

          #html.nav(aria-label: "In this note")[#html.a(href: "#unchanged")[Unchanged-source coverage] · #html.a(href: "#core-option")[Option example] · #html.a(href: "#core-string")[String example] · #html.a(href: "#core-array")[Array example] · #html.a(href: "#functions")[Callbacks] · #html.a(href: "#option")[Option API] · #html.a(href: "#iterators")[Iterator / Iterable] · #html.a(href: "#list")[LinkedList / Node] · #html.a(href: "#string")[String API]]
        ]
        #html.section(id: "unchanged")[#include "/research/stdlib/unchanged.typ"]
        #html.section(id: "core-option")[#include "/research/stdlib/unchanged-option.typ"]
        #html.section(id: "core-string")[#include "/research/stdlib/unchanged-string.typ"]
        #html.section(id: "core-array")[#include "/research/stdlib/unchanged-array.typ"]
        #html.section(id: "functions")[#include "/research/stdlib/contracts.typ"]
        #html.section(id: "option")[#include "/research/stdlib/option.typ"]
        #html.section(id: "iterators")[#include "/research/stdlib/iterator.typ"]
        #html.section(id: "list")[#include "/research/stdlib/linked-list.typ"]
        #html.section(id: "string")[#include "/research/stdlib/string.typ"]
      ]
    ]
  ]
]
