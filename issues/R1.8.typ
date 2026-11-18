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
    *Closed — restricted structural operations and source regeneration accepted.*
    The prose now separates user, translator, and agent statements. User
    specifications originate in Cangjie comments; the agent cannot modify
    their translated obligations or translator-generated obligations.

    The permitted structural operations are explicitly limited to adding
    assertions, specifying loop invariants, and adding function pre/postconditions
    only for non-public functions where there are no user-required contracts.
    The later non-public restriction strengthens the accepted policy without
    reopening this issue. Read together with the protection rule, the permitted
    operations exclude editing executable code, deleting containing
    declarations, moving protected contracts, or relabelling their ownership.
    Specifying a loop invariant does not override the prohibition on modifying
    a user- or translator-owned invariant. This resolves the earlier concern
    that arbitrary tree operations could bypass text-level protection.

    The new source-change paragraph makes regeneration and reproving of modified
    functions the fallback. Revised Cangjie and its user-written comments remain
    authoritative; preservation of old agent annotations is only an optimization,
    not permission to redirect protected obligations. Renaming, removal, or
    splitting is therefore an author source change, not an agent repair action.
    This agrees with the source authority and regeneration accepted in R1.4.

    The preceding review considered two association-management designs:
    #options[
      + Regenerate protected obligations from revised source and comments,
        rejecting ambiguous attachments until the user resolves them.
      + Permit migration proposals, with user approval for changes to the
        authoritative contract-to-declaration association.
    ]
    The author has specified the regeneration fallback, not a separate migration
    approval workflow or a detailed ambiguity-handling interface. Those extra
    mechanisms are not required to settle this high-level ownership policy.

    Closure accepts the stated edit restrictions, not evidence that an
    implementation enforces them. Translation preservation remains in R1.11;
    dependency invalidation and binding proof results to current source remain
    in R1.13. The regeneration fallback does not authorize stale caller proofs.
    Generated-contract admissibility and caller obligations are addressed
    separately in R1.9; ownership protection alone is not their justification.
  ]
]
