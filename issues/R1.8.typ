#let history(options, answer, followup) = [
  *Who owns each obligation, and what makes that ownership authoritative?*
  An annotation marked “user-owned” is not protected if the LLM can relabel,
  remove, move, or detach it from the declaration it constrains. Translator
  obligations and LLM suggestions also have different authority despite sharing
  the second category. What is the authoritative user specification, how is its
  association with source preserved across edits, and who approves changed
  obligations when a declaration is renamed, removed, or split?
  The answer should define ownership and approval rules, not a storage format.
  #followup[
    *Closed.*
    The prose separates user, translator, and agent statements. User
    specifications originate in Cangjie comments; the agent cannot modify
    their translations or translator-generated obligations. Permitted edits
    are limited to adding assertions, loop invariants, and pre/postconditions
    on non-public functions without user contracts. This excludes editing
    executable code, deleting declarations, moving protected contracts, or
    relabelling ownership, which resolves the concern that tree edits could
    bypass text-level protection.

    Renaming, removing, or splitting a declaration is an author source change:
    affected functions are regenerated from the revised source and reproved.
    Keeping old agent annotations is only an optimization. Of the two
    association designs considered —
    #options[
      + Regenerate protected obligations from revised source and comments,
        rejecting ambiguous attachments until the user resolves them.
      + Permit migration proposals, with user approval for changes to the
        authoritative contract-to-declaration association.
    ]
    — the author chose regeneration; no migration workflow is required.
  ]
]
