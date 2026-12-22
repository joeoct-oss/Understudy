# What differs by platform

What a stubbed request does differently on Linux and on Apple platforms, and what to write so a test passes on both.

## Overview

`UnderstudyHTTP` runs on every platform the package does. Most tests need nothing from this page. It lists the places where Foundation itself differs, for a package whose tests also run on Linux.

| What | Apple platforms | Linux |
|---|---|---|
| Body of `upload(for:from:)` | Recorded | Records as empty: send it in `httpBody` with `data(for:)` |
| Headers in `httpAdditionalHeaders` | Recorded | Not recorded |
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

On Linux, Foundation stops the process when a stub asks it to follow a redirect, so the stub follows it as Linux's own loader would:

- The task's `currentRequest` keeps the first request.
- The delegate given to an async call, such as `data(for:delegate:)`, isn't asked. Linux doesn't ask it for a real server either.
- A loop stops after 20 redirects with `URLError(.httpTooManyRedirects)`. On Apple platforms the session's own limit applies.

### Downloads

On Linux, Foundation gives a stubbed download no file of its own, so the stub writes the body to a temporary file and records it where Foundation looks for it. That place is internal to Foundation. If a later version moves it, the download fails with `URLError(.cannotCreateFile)` and the test fails at the route's line, saying why.

A completion handler alone gets no progress on either.

## See Also

- <doc:TestABodyThatArrivesInParts>
- <doc:TestADownload>
- <doc:FollowARedirect>
