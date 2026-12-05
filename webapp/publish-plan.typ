// From the repository root, regenerate the page served by webapp/server.py:
// typst compile --root . --features html --pretty webapp/publish-plan.typ webapp/plan-complete.html
#show heading.where(level: 1): it => html.h1(it.body)
#show heading.where(level: 2): it => html.h2(it.body)
#html.html(lang: "en")[
  #html.head[
    #html.meta(charset: "utf-8")
    #html.meta(name: "viewport", content: "width=device-width, initial-scale=1")
    #html.title[Complete thesis proposal · FormalCangjie]
    #html.link(rel: "stylesheet", href: "/style.css")
  ]
  #html.body[
    #html.a(class: "skip-link", href: "#main-content")[Skip to proposal]
    #html.nav(class: ("tabs", "research-nav"), aria-label: "Workspace")[
      #html.a(class: "tab", href: "/")[Workspace]
      #html.a(class: "tab", href: "/research.html")[Research]
    ]
    #html.main(id: "main-content", class: "research-main", tabindex: -1)[
      #html.article(class: ("research-article", "proposal"))[#include "/plan-complete.typ"]
    ]
  ]
]
