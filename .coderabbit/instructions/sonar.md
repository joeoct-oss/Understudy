---
id: sonar
paths:
  - "scripts/sonar-scan.sh"
---

# SonarQube Cloud scan

The rules, gate and server-side settings come from the organization's shared settings, not from this repository; the scan script passes only the scanner's own flags. Flag a change that moves test code into `sonar.sources` or package code into `sonar.tests`, that drops a language folder (scripts, Tools, Benchmarks) from the analysis, or that adds a scanner flag for something the server holds, such as an exclusion or an ignored rule. `.github` stays out on purpose: zizmor, in CI's fast checks, alone owns the workflows' security, and actionlint their syntax.
