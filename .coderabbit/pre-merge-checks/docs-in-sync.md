---
id: docs-in-sync
name: "Docs in sync"
mode: warning
report: platform
---

# Docs in sync

Fail if the PR changes a behaviour, a public API, a script's options, a workflow's checks or a written rule, and a doc in the repo that states the old version (README, CONTRIBUTING, CODE_STYLE, TESTING, DocC articles, doc comments, script usage text) still states it after the PR. Name each such doc and the line. A fact has one home: another doc may link to it instead of restating it.
