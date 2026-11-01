#let history(options, answer, followup) = [
  *What does “verified” promise besides a postcondition on normal return?*
  Choose whether the claim includes termination, runtime-error freedom, and
  exceptional exits. Partial correctness alone can admit a diverging function
  without establishing that it ever returns a result. Also, separation of proof
  text does not remove the need for someone to specify intended behavior:
  what must a verification-unfamiliar user supply and approve, and what remains
  an explicitly trusted assumption rather than a checked property?
  #answer[]
]
