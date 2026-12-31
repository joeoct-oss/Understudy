# What differs by platform

What a stubbed request does differently on Linux and on Apple platforms, and what to write so a test passes on both.

## Overview

`UnderstudyHTTP` runs on Apple platforms and on Linux. It also builds for Android, where its own tests don't run yet, so this page says nothing about it. Most tests need nothing from this page. It lists the places where Foundation itself differs, for a package whose tests also run on Linux.

| What | Apple platforms | Linux |
|---|---|---|
| Body of `upload(for:from:)` | Recorded | Records as empty: send it in `httpBody` with `data(for:)` |
| Headers in `httpAdditionalHeaders` | Recorded | Not recorded |
| Name of a header set with `setValue(_:forHTTPHeaderField:)`, such as `X-API-Key` | Recorded as written | Recorded as `X-Api-Key`: read it with ``RecordedRequest/header(_:)``, which takes any case |
| `bytes(for:)` | Reads a body part by part | Doesn't exist: use a data delegate |
| `didWriteData` on the delegate given to `download(for:delegate:)` | None | One for each part |
| A downloaded file, once your handler returns | Removed by the session | Stays until you move or remove it |

### A body in parts

- A part reaches a data delegate in order on both. The loading system can hand it two parts sent together in one piece.
- `data(for:)` and a completion handler get the parts joined on both. On Linux a stream keeps them until it ends.
- On Apple platforms, a part sent right before `failing(with:)` or `fail(with:)` can be dropped, so the reader may get only the error. Wait for the code to react to the part before you fail the stream.
- On Apple platforms, a `text/plain` body is held until it ends, so each answer in parts carries `X-Content-Type-Options: nosniff`, unless the test sets that header itself.
- On Linux, suspending a task stops its stream, as a cancel does.

### Redirects

Who follows a redirect decides what the task shows afterwards:

- On Apple platforms the session follows it, with its own limit, unless a delegate has the `urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)` method.
- When a delegate has it, and always on Linux, the stub asks the delegate and follows the redirect as Linux's own loader would. Foundation on Linux stops the process when a stub asks it to follow one.

A redirect the stub follows differs in two ways: the task's `currentRequest` keeps the first request, and a loop stops after 20 redirects with `URLError(.httpTooManyRedirects)`.

On Linux, the delegate given to an async call, such as `data(for:delegate:)`, isn't asked. Linux doesn't ask it for a real server either.

### Downloads

On Linux, Foundation gives a stubbed download no file of its own, so the stub writes the body to a temporary file and records it where Foundation looks for it. That place is internal to Foundation. If a later version moves it, the download fails with `URLError(.cannotCreateFile)` and the test fails at the route's line, saying why.

A completion handler alone gets no progress on either.

## See Also

- <doc:TestABodyThatArrivesInParts>
- <doc:TestADownload>
- <doc:FollowARedirect>
