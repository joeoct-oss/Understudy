---
id: coderabbit-config
paths:
  - ".coderabbit.yaml"
  - ".coderabbit/**"
---

# CodeRabbit's own config

`.coderabbit.yaml` uses CodeRabbit's V3 schema (`version: 3`); review instructions live in
`.coderabbit/instructions/` and pre-merge checks in `.coderabbit/pre-merge-checks/`. Flag a key the
V3 reference doesn't have or a `pre_merge_checks` or `path_instructions` key in the YAML (both are
errors in V3). Flag a change that turns on the summary, labels, suggested reviewers, art or
fortunes, or anything that writes commits, edits the PR description or comments on issues; that
drops a file type's instructions; that removes a path from review without saying why it can't be
reviewed by reading; that turns off a linter without naming the CI job that runs it instead; or
that moves a check between `warning` and `error` without a reason in the pull request. A document
needs front matter with `id` and, for a check, `mode` and `report`; an enabled document needs a
non-empty body.
