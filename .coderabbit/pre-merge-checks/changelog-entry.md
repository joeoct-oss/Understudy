---
id: changelog-entry
name: "CHANGELOG under Unreleased"
mode: warning
report: platform
---

# CHANGELOG under Unreleased

Pass if the PR's head branch starts with dependabot/. Pass if the diff adds an entry file, changelog/<issue number>-<plain words>.md, or adds or changes a line of CHANGELOG.md under the "## Unreleased" heading, or moves the entry files and the Unreleased entries under a new version heading (a release PR). Also pass if there is no entry in either place, none of CHANGELOG.md, Package.swift and the files under Sources/ changes, and the description says why there is no entry. Fail otherwise, and also if a changed CHANGELOG.md line sits under an already released version heading.
