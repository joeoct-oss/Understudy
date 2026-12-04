---
id: settings-files
paths:
  - "**/*.yml"
  - "**/*.yaml"
---

# Settings files

Settings files: Dependabot (.github/dependabot.yml), Codecov (codecov.yml), the Swift Package Index (.spi.yml), CodeRabbit (.coderabbit.yaml) and the workflows. Each opens with a comment that says what the file is for and why each choice was made; flag a changed setting whose comment no longer matches it. Flag a key the tool's schema doesn't have or a value of the wrong type, since these tools often ignore an unknown key without an error. Flag a change that adds anything paid, that turns on a pull request comment or annotation from Codecov (the AI reviews, CodeRabbit and Gitar on trial, are the only comments on a PR), or that lowers Codecov's patch target or project threshold. Flag a change that weakens the size limits in `.swiftlint-shared.yml` or the nested `Tests/` and `Benchmarks/` `.swiftlint.yml` files. `.swiftlint-shared.yml` and `.swift-format` are copies of the organization's shared Swift settings and change only as whole copies of a new shared version: flag an edit to either that the pull request doesn't say comes from the shared settings, and a setting in `.swiftlint.yml` that overrides a shared one other than `strict`, the paths and Understudy's own custom rules.
