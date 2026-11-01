I'm writing thesis on subject: Cangjie automatic code verification using LLM. The side main goal is to make it formally strong (no hidden check bypasses that LLM can exploit). Main goal is make a proof maintenance cheap.

We need to make comprehensive doc of the whole solution (without implementation details though).
How we gonna work:
1. I will write a document with maybe some parts missing
2. The agent must firstly review the previously not reviewed part of what I wrote and challenge it, lookgin for holes, inconsistencies, and so on. Agent can only modify the special sections (decide on section format first, then replace this text) where agent will write questions about the solutions and decisions I make, which must be answered by me in document, or point to mistakes, suggesting if possible multiple solutions.
3. Next I will look through questions and mistakes answering and choosing the more appropriate solution.
4. Agent will review my answers, mark those that are ok as closed. Then if there are still some open questions, move to step 3, else to step 5.
5. Look through new notes with things that are not done yet and suggest a solution for it (these things usually marked as `#note`).
6. After the last step I will again write new sections of the document and the process begins again from step 1.

We do this because it's good to keep track of rejected solutions and be prepared to answer tought questions about the work.
