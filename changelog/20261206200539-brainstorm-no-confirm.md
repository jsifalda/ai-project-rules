# brainstorm states its assumptions and never waits for a confirmation

- Step 0 takes the text sent with the skill as the problem and passes it to `rephrase` unchanged. No text → it uses the latest request and lists that as an assumption.
- It settles facts from the conversation, a named file or link first. A request with more than one reading → it picks one, lists it as an assumption and names the others.
- It shows one merged `Assumptions:` list in place of the one `rephrase` ends with, always, adds one line that invites a correction, and goes on to the ideas in the same reply. Version 1.1.
- Why: the confirm step stopped every run for a reply, and blocked the unattended `friction-review` recipe that calls the skill. Listed assumptions catch a misread without the wait.
