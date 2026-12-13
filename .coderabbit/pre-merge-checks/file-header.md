---
id: file-header
name: "New source files carry the author header"
mode: error
report: coderabbit
paths:
  - "**/*.swift"
  - "**/*.sh"
  - "**/*.py"
---

# New source files carry the author header

Fail if an added or renamed .swift file doesn't open with this header, with the file's own name and the year it was created, or if the header names another author:

```swift
//
//  FileName.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//
```

A .sh or .py file has the same lines as # comments, right after its #!/usr/bin/env line. A shared file, whose header or docstring says "This is a shared file", such as scripts/fix-swift-style.py or scripts/lint.sh, is an unchanged copy of one of the organization's shared files, so its header names that file's home and is not checked. Source fixtures inside string literals in tests are not files and need no header. Pass otherwise. Name each file whose header is missing or wrong.
