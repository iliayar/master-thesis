#let history(options, answer, followup) = [
  *Which description of FormalCangjie is the current one?*
  The new section and the earlier “Intermediate Cangjie dialect” section now
  disagree:
  + The new section says FormalCangjie “would not have a syntax”, but its
    sidenote presents it as Cangjie with type and macro annotations, and all
    examples use that form.
  + The dialect section says user annotations are “specially formatted comments
    in Cangjie code”; the translation section says they are macro annotations.
  + Both sections list the added constructs. Only the earlier list has
    predefined axioms; only the new one has syntax.

  Ownership must also not depend on the spelling: if the agent's view of
  FormalCangjie uses the same `@Requires`, a user contract and an agent
  contract look identical. R1.8 settled that categories come from origin
  (user contracts are regenerated from source); the structured data must
  record that origin.

  State which form is canonical (the structured data, with Cangjie macros as
  the source syntax for user contracts?) and which section owns the construct
  list.
  #options[
    + Keep “Intermediate Cangjie dialect” for the authority policy (categories,
      allowed agent edits, trust) and move the construct list and syntax into
      the new section, removing the duplicate list.
    + Merge both sections into one.
  ]
  #followup[
    *Closed.*
    + “No syntax” is removed. The structured data is canonical; Cangjie with
      type and macro annotations is a presentation of it.
    + User contracts are “special annotations” in Cangjie code in both
      sections, matching the macro syntax.
    + Ownership is an attribute of the structured data, not the annotation
      spelling; the `// attr:USER` comment only displays it. This agrees with
      R1.8. When an edited text view is read back, ownership still comes from
      regenerating user contracts from Cangjie source, not from that comment.
    + `@Axiom` is now marked user-owned. The predefined axioms of the dialect
      list are therefore the translator's trusted base (R1.3), not written as
      `@Axiom`. Both lists then describe the same constructs; keeping two
      lists is a presentation choice.
  ]
]
