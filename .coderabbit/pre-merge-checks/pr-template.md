---
id: pr-template
name: "PR template filled in"
mode: warning
report: platform
---

# PR template filled in

Pass if the PR's head branch starts with dependabot/. Otherwise the description must follow .github/pull_request_template.md. Fail if any of these headings is missing: "What changed and why", "Merge method", "Tests", "Docs and CHANGELOG", "Checklist". Fail if "What changed and why" holds no text of the author's own (HTML comments and the template's placeholder text don't count), or doesn't say why the change is made. Fail if "Merge method" doesn't name squash or a merge commit with a reason, or names a rebase merge. Fail if "Tests" neither names what the tests pin nor says why no test is needed. Unticked checkboxes alone don't fail this check.
