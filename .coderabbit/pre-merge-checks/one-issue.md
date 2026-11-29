---
id: one-issue
name: "One issue per PR"
mode: warning
report: platform
---

# One issue per PR

Pass if the PR's head branch starts with dependabot/. Otherwise count the lines in the description that start with "Closes", "Fixes" or "Resolves" followed by an issue reference (#n or owner/repo#n), and the lines that start with "Part of" followed by one. Fail if there are two or more closing lines, or a closing line holds more than one reference. Fail if there is no closing line and no "Part of" line, or if a reference is still the template's placeholder.
