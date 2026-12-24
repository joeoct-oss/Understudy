# Spy plugin sample

A small macOS app whose tests use spies that `GenerateSpiesPlugin` writes. Open `PluginSample.xcodeproj` in Xcode 16 or later and press ⌘U. Xcode may ask once to trust Understudy's macros.

Three modules each mark a protocol with `// understudy:spy`, and none of them depends on Understudy:

| Module | Protocol | What it shows |
|---|---|---|
| [`Packages/Domain`](Packages/Domain), a local package | `UserStorage` | A public protocol in a package. |
| [`Account`](Account), a framework | `SyncedUserStorage` | A protocol whose parent, `UserStorage`, is in another module. |
| [`SampleApp`](SampleApp), the app | `LinkOpener` | An internal protocol. |

The test target, [`SampleAppTests`](SampleAppTests), is the only one set up for Understudy: it links the `Understudy` product and has `GenerateSpiesPlugin` under Build Phases, Run Build Tool Plug-ins. It also links `Domain` itself, since the plugin reads only the local packages the test target links.

The project adds Understudy as the package in the folder above, so it always tests this checkout. In your own project, add it by its URL instead; [the plugin's article](../Sources/Understudy/Understudy.docc/Articles/GenerateSpiesForProtocolsInOtherModules.md) has the steps and what Xcode asks you to trust.

[`scripts/test-plugin-sample.sh`](../scripts/test-plugin-sample.sh) builds and tests it from the command line, as CI does.
