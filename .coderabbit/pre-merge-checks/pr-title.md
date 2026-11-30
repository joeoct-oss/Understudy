---
id: pr-title
name: "Pull request title"
mode: warning
report: platform
---

# Pull request title

Pass if the PR's head branch starts with dependabot/. Otherwise the title starts with its purpose in square brackets and one space, such as "[Fix] Stop the clock hop", and the purpose is one of Feature, Fix, Docs, Test, Refactor, CI, Chore, Setup, Planning, Analysis or Release, in that case. The required Pull request rules check fails a title without one, so warn only when the purpose doesn't fit the change, such as "[Docs]" on a change to `Sources/`. After the prefix the title is one plain imperative sentence that says exactly what changes, with no other prefix, no issue or ticket number and no jargon.
