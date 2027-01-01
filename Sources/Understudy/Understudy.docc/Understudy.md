# ``Understudy``

Mocks and fakes for your Swift tests, written for you.

## Overview

Understudy writes test doubles: stand-ins a test uses in place of a real dependency, such as a network client, a database or a clock, so the test decides what the dependency answers and can check how it was called. Mark the functions and properties your double stands in for, and the ``GenerateSpies()`` macro writes a spy for each one, which records every call and answers the way your test says.

New to Understudy? Start with the tutorials, <doc:/tutorials/Understudy>: the first writes a double and a test for it in about ten minutes, and the next ones script answers, check calls, test code that waits, answer network requests and build sample values. Each guide below answers one question with a worked example, and the articles under Writing doubles hold the rest of the rules: what each kind of requirement gets, and what the macros refuse. These pages are the one home of those rules; the [README](https://github.com/joeoct-oss/Understudy#readme) only links here.

The test clock is here too: ``TestClock`` moves only when your test moves it. `@Sample`, which writes complete sample values for structs, classes and enums, is in its own product, `UnderstudySamples`.

## Topics

### Essentials

- <doc:/tutorials/Understudy>
- <doc:SetUpUnderstudy>
- <doc:WhatVersionOnePromises>

### Guides

- <doc:ScriptAnswersByArgument>
- <doc:TestCodeThatWaits>
- <doc:FeedAStreamToTheCodeUnderTest>
- <doc:TestRetriesAndTimeouts>
- <doc:CheckCallsAcrossDoubles>
- <doc:GiveEachTestItsOwnStaticSpies>
- <doc:KeepBuildsAndTestsFast>
- <doc:CheckThatAMockWasUsed>
- <doc:UseUnderstudyInXCTestTests>
- <doc:ExpectARangeOfCalls>
- <doc:DoubleAProtocolThatDeclaresAnInitializer>
- <doc:DecodeAndServeRecordedJSON>

### Writing doubles

- <doc:ScriptASpyAndReadItsCalls>
- <doc:DoublePropertiesAndSubscripts>
- <doc:DoubleGenericFunctionsAndActors>
- <doc:GenerateADoubleNextToYourProtocol>
- <doc:GenerateSpiesForProtocolsInOtherModules>
- <doc:SpyOnAWorkingFake>
- <doc:WriteASpyByHand>
- <doc:WhatTheMacrosRefuse>

### Macros

- ``GenerateSpies()``
- ``Spied()``
- ``SpiedProperty()``
- ``Recorded``

### Spies

- ``Spy``
- ``ThrowingSpy``
- ``PropertySpy``
- ``WorkingFake``
- ``WorkingActor``
- ``WorkingFakeType``
- ``FakeOnAnyActor``

### Waiting for calls and time

- ``HeldCall``
- ``TestClock``

### Feeding a stream

- ``StreamFeed``
- ``ThrowingStreamFeed``
- ``StreamFeeds``
- ``StreamNotListenedTo``
- ``SpyFeed``

### Checking calls

- ``CallOrder``
- ``Watched``
- ``CallOrderBuilder``
- ``VerificationLocation``

### Fixture files

- ``Fixture``
- ``FixtureNotFound``
- ``FixtureDecodingFailed``
- ``FixtureNameAmbiguous``

### Test traits

- ``VerifiesMocks``
- ``FreshSpies``
- ``FreshSpiesRun``
- ``StaticSpies``
