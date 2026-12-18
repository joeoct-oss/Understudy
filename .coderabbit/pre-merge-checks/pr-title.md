---
id: pr-title
name: "Pull request title"
mode: warning
report: platform
---

# Pull request title

Pass if the PR's head branch starts with dependabot/. Otherwise the title starts with its purpose in square brackets and one space, then its area in square brackets and one space, such as "[Fix] [Clock] Stop the hop". The purpose is one of Feature, Fix, Docs, Test, Refactor, CI, Chore, Setup, Planning, Analysis or Release, in that case, and the area names the epic or feature the pull request belongs to. The required Pull request rules check fails a title without its purpose but doesn't check the area, so warn when the area is missing, when it spells an area earlier pull requests name differently, and when the purpose doesn't fit the change, such as "[Docs]" on a change to `Sources/`. After the two prefixes the title is one plain imperative sentence that says exactly what changes, with no other prefix, no issue or ticket number and no jargon.
