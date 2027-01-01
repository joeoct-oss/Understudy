# What 2.x promises

What every 2.x version keeps, and what a minor or a patch version may change.

## Overview

Versions follow [Semantic Versioning](https://semver.org/). A change that would break any promise here waits for 3.0.0, with no exceptions.

- **Your tests keep compiling.** Nothing public in one 2.x version is removed or renamed in a later one, no signature, argument label or default changes, and no protocol gains a requirement you'd have to write. [CI](https://github.com/joeoct-oss/Understudy/blob/main/.github/workflows/ci.yml) compares the public API of every library, `Understudy`, `UnderstudySamples` and `UnderstudyHTTP`, with the latest release, builds a use of every macro with each of its argument labels, and fails a change that breaks this.
- **Some public types are only for the code the macros write.** They are public because that code names them, the docs leave them out, and they can change with it. A test has no use for them.
- **The code the macros write can improve in a minor version,** as long as code that uses the double still compiles. An initializer argument can gain a default, and a requirement the macros refused can become one they write. Their error messages and fix-its can be reworded.
- **The spies the plugin writes stay where your tests expect them.** `GenerateSpiesPlugin` keeps its name, and so does its marker, `// understudy:spy`. A marked protocol keeps its spy, with the name and the API ``GenerateSpies()`` gives it. A module the plugin reads today is still read. In an Xcode project, `understudy-spies.txt` keeps its name, the folders it is looked for in, and the form of its lines. See <doc:GenerateSpiesForProtocolsInOtherModules>.
- **The rest of the plugin can change in a minor version.** It can read more modules, write a spy for a protocol it refused, and word its messages another way. What it keeps in its own build folder can change too: the names of the files it writes, the lists its commands pass each other, and its tool's command line. No project should read those.
- **The same toolchains keep working:** Swift 6.2 or later, in Swift 5 or Swift 6 language mode, and swift-syntax 602 or later. The swift-syntax range only grows.
- **The same platforms keep working:** the ones <doc:SetUpUnderstudy> lists.
- **Patch versions fix bugs, and may complete something already shipped,** such as a case a macro or the plugin didn't cover yet. A change in behaviour your tests could notice, other than a fix, waits for a minor version and is listed in the [CHANGELOG](https://github.com/joeoct-oss/Understudy/blob/main/CHANGELOG.md).

To move a project from 1.x, see <doc:MoveFromVersionOne>.

## See Also

- <doc:MoveFromVersionOne>
- <doc:SetUpUnderstudy>
- <doc:WhatTheMacrosRefuse>
