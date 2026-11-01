I'm writing thesis on subject: Cangjie automatic code verification using LLM. The side main goal is to make it formally strong (no hidden check bypasses that LLM can exploit). Main goal is make a proof maintenance cheap.

We need to make comprehensive doc of the whole solution (without implementation details though).
How we gonna work:
1. I will write a document with maybe some parts missing
2. The agent must firstly review the previously not reviewed part of what I wrote and challenge it, lookgin for holes, inconsistencies, and so on. Agent can only modify the special sections (`#issue` blocks inline after the relevant section, using the format below) where agent will write questions about the solutions and decisions I make, which must be answered by me in document, or point to mistakes, suggesting if possible multiple solutions.
3. Next I will look through questions and mistakes answering and choosing the more appropriate solution.
4. Agent will review my answers and check that the current original text agrees with the chosen solutions, marking issues as closed only when both agree. If revised text contradicts an accepted solution, reopen the relevant issue and explain the conflict without rewriting my prose. Then if there are still some open questions, move to step 3, else to step 5.
5. Look through new notes with things that are not done yet and suggest a solution for it (these things usually marked as `#note`).
6. After the last step I will again write new sections of the document and the process begins again from step 1.

We do this because it's good to keep track of rejected solutions and be prepared to answer tought questions about the work.

Review format and boundaries:
- Review technical content only, not language or style.
- Use `#issue("R1.1", kind: "hole")[...]`, with stable round/item IDs and a kind (`question`, `mistake`, `inconsistency`, or `hole`). Store each issue's `open`/`closed` status once in the `issue-statuses` dictionary in the review helpers; both the issue and its source references use that entry. Do not renumber existing items.
- Each issue contains the concern, a question, optional numbered alternatives inside `#options[...]`, and an initially empty `#answer[]` slot. Only the user writes or edits answers.
- Only the agent changes status. If an answer needs more discussion, append `#followup[...]` and another empty `#answer[]` slot in the same issue; preserve earlier questions, answers, and rejected alternatives.
- Render open issues in red. Render closed issue headings in green and hide their contents by default, retaining all questions, answers, and rejected alternatives in the source. A top-level Typst variable `expand-closed-issues` controls whether closed contents are rendered.
- Highlight the original passages each issue concerns with `#related("R1.1")[original text]` and add clickable superscript issue IDs, similar to footnote references, linking to the corresponding issue heading. Use `#related(("R1.1", "R1.2"))[...]` for multiple issues. Each reference uses its issue's status color; a shared highlight stays red while any related issue is open, becoming green when all are closed. For omissions, annotate the closest relevant claim or scope statement.
- Agent-owned review helpers are between `// BEGIN AGENT REVIEW HELPERS` and `// END AGENT REVIEW HELPERS` in `plan.typ`.
- Preserve author prose and notes. The agent may add or adjust highlight/reference wrappers without changing their enclosed wording, in addition to editing review blocks and helpers. Keep those references aligned with revised prose; do not preserve stale associations after the user moves or rewrites a passage.
- On every review, compare revised original text with the recorded accepted solutions, not just with the prior wording or new answers. Check relevant closed issues too; reopen contradictions and append a follow-up explaining what no longer agrees. Do not close an issue solely because its answer is satisfactory while the original text still conflicts.
- Treat `#note` blocks as step-5 work, deferred until open review questions are resolved.
- Commit each completed agent step with jj. Use that commit as the next review baseline; compare author-text changes (including edits in already reviewed sections) and new answers against it. Record the reviewed scope and round in the commit description. Commit the initial review in the current change, then leave a fresh working change for user answers.
