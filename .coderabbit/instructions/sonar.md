---
id: sonar
paths:
  - "sonar-project.properties"
---

# SonarQube Cloud settings

Flag a change that moves test code into sonar.sources or package code into sonar.tests, that excludes a file or a rule to make an issue go away instead of fixing it (an exclusion needs a comment that says why the rule doesn't apply), or that drops a language folder (scripts, Tools, Benchmarks) from the analysis. `.github` stays out on purpose: zizmor, in CI's fast checks, alone owns the workflows' security, and actionlint their syntax.
