#let history(options, answer, followup) = [
  *What result will demonstrate cheaper proof maintenance?*
  The abstract assumes that LLMs make verification cheap, but separates neither
  initial specification work from maintenance nor human effort from model cost.
  What is the primary measurable claim, the comparison baseline, and the set of
  source changes on which it will be evaluated? Count failed repairs and human
  specification decisions as well as successful automated repairs. How will
  correctness requirements be held fixed so that weakening them cannot count as
  cheaper maintenance?
  #options[
    + Compare manual and LLM-assisted repair under the same verification pipeline.
    + Compare the proposed contract-preserving repair with full dependent
      re-verification, recording human intervention and verification work.
  ]
  #answer[I don't think this is a question to cover in abstract (is it?), this part is for evaluation. But answering the question we are moving to completely removing human interaction with proofs itself, original contracts off-course are written by human (or at least reviewed). And yes for the maintenance we will need to compare with reverification of failed proofs without knowledge about previous specific function's contracts]
  #followup[
    *Deferred to Evaluation — open, nonblocking.*
    Agreed: the evaluation protocol does not belong in the abstract. The revised
    text now distinguishes proof work delegated to the LLM from high-level
    contracts supplied by the developer, consistent with your answer. Treat
    eliminating human proof interaction as the research objective, not an
    already established result.

    Your proposed comparison is recorded: repair without knowledge of the
    changed function's previous contracts. When writing Evaluation, specify
    exactly what source, contracts, prior proofs, and resources each approach
    receives, and how failed proofs are identified. Define the change set,
    human intervention and model-cost measures, failure reporting, and fixed
    correctness requirements. These remaining questions are deferred, not
    requests for additional abstract detail.
  ]
  #answer[]
]
