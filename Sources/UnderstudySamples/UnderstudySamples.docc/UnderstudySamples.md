# ``UnderstudySamples``

Complete sample values for your structs, written for you.

## Overview

A test usually cares about one or two properties of a value, yet has to pass every one of them to build it. Mark a struct with ``Sample()``, and the macro writes `static func sample(...)` on it: one parameter for each property, each with a default, so the test names only the values it is about. ``SampleDefault(_:)`` gives one property a default of your own.

`UnderstudySamples` knows nothing about spies, so add it to the target that declares the struct, even an app target: `sample(...)` is written inside `#if DEBUG`, so a release build carries none of it. The defaults for each type and the macro's limits are on the ``Sample()`` page. Test doubles are in [Understudy](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy).

## Topics

### Macros

- ``Sample()``
- ``SampleDefault(_:)``
