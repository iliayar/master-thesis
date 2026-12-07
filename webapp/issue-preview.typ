// Standalone saved history: deliberately independent of proposal.typ and issue status.
#import (sys.inputs.at("issue-path")): history

#set page(width: 92mm, height: auto, margin: 4mm, fill: white)
#set text(size: 11pt, fill: rgb("#243126"))
#set par(justify: false, leading: 0.7em)
#set heading(numbering: none)
#set raw(syntaxes: if sys.inputs.at("cangjie-syntax", default: "false") == "true" {
  "assets/cangjie.sublime-syntax"
} else { () })

#let options(body) = block(above: 1em, below: 1em)[
  *Alternatives:* #body
]
#let answer(body) = block(
  width: 100%, inset: 0.7em, fill: rgb("#edf0e6"), radius: 3pt,
  above: 1em, below: 1em, breakable: true,
)[
  *Author answer:* #body
]
#let followup(body) = block(above: 1em, below: 1em)[
  *Reviewer follow-up:* #body
]

#history(options, answer, followup)
