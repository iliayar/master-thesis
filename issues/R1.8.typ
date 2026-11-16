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
    *Partially resolved — ownership categories and edit policy accepted.*
    The revised prose distinguishes user, translator, and agent statements.
    User specifications are authoritative comments in Cangjie, translated into
    protected FormalCangjie annotations; translator-generated obligations are
    also protected from agent edits. This resolves their earlier conflation.
    Structural editing is a suitable enforcement approach and agrees with
    the authority policy accepted in R1.4.

    Two rules remain to be stated:
    + *What structural edits preserve.* Structured operations alone do not
      guarantee protection: a tree operation could remove a containing node,
      change an ownership label, or move an unchanged contract from one
      function to another. Require permitted agent edits to preserve the
      executable program and protected obligations, including their ownership
      and association with the declaration or program point they constrain.
      The agent must not choose which nodes count as protected. An API-level
      invariant is enough; no storage layout or redundant second checker is
      required. Generated-contract weakening remains in R1.9.
    + *What happens after author source changes.* When a declaration is renamed,
      removed, or split, which source association is authoritative for the
      next verification run, and may an old annotation be reused or reattached?
      The earlier regeneration decision is accepted; clarify how ambiguous or
      orphaned associations are handled rather than letting the agent silently
      redirect a user obligation.
      #options[
        + Regenerate protected obligations from the revised Cangjie source and
          comments; reject ambiguous attachments until the user resolves them.
          Old agent proof annotations may be repaired, but confer no authority
          to move or drop protected obligations.
        + Permit migration proposals, but require user approval for changes to
          the authoritative contract-to-declaration association.
      ]
      Detailed regeneration and proof invalidation remain in R1.11/R1.13.
  ]
  #answer[]
]
