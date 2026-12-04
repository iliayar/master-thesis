#let history(options, answer, followup) = [
  *What result will demonstrate cheaper proof maintenance?*
  Against which baseline and source changes will maintenance be cheaper,
  at fixed correctness requirements? Separate initial specification from
  repair, human effort from model cost, and count failures as well as successes.
  #options[
    + Compare manual and LLM-assisted repair under the same verification pipeline.
    + Compare the proposed contract-preserving repair with full dependent
      re-verification, recording human intervention and verification work.
  ]
  #answer[I don't think this is a question to cover in abstract (is it?), this part is for evaluation. But answering the question we are moving to completely removing human interaction with proofs itself, original contracts off-course are written by human (or at least reviewed). And yes for the maintenance we will need to compare with reverification of failed proofs without knowledge about previous specific function's contracts]
  #followup[
    *Deferred to Evaluation — open, nonblocking.*
    The protocol belongs in Evaluation, not the abstract. Human-written or
    reviewed contracts remain; eliminating human proof work is the goal,
    not a result. The chosen baseline repairs without the changed function's
    previous contracts. Specify each side's inputs (source, contracts, prior
    proofs), resources, change set, human interventions, costs and failures;
    do not count weaker requirements as cheaper repairs.
  ]
  #answer[]
]
