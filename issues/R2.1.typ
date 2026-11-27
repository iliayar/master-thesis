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
  #answer[]
]
