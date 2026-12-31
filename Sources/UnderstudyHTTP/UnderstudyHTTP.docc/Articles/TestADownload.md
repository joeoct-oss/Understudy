# Test a download

Serve a file to code that uses a download task, and check what it saved.

## Overview

A route answers a download task as it answers `data(for:)`: the request is recorded and matched by its method and path, and the answer's body becomes the downloaded file. It works with `download(for:)`, `download(from:)`, a completion handler and a download delegate.

This downloader keeps each quarter's report in a folder. It moves the file as soon as it has it, as `URLSession` asks:

```swift
struct ReportDownloader {
    let session: URLSession
    let folder: URL

    func download(quarter: Int) async throws -> URL {
        let name = "q\(quarter).pdf"
        guard
            let address = URL(
                string: "https://api.example.com/reports/\(name)"
            )
        else {
            throw URLError(.badURL)
        }
        let (temporaryFile, _) = try await session.download(
            from: address
        )
        let savedFile = folder.appendingPathComponent(name)
        try FileManager.default.moveItem(
            at: temporaryFile,
            to: savedFile
        )
        return savedFile
    }
}
```

The test serves the bytes and reads the saved file:

```swift
let server = StubServer()
let reportBytes = Data("quarterly report".utf8)
server.route(.get, "/reports/q3.pdf")
    .willReturn(.data(reportBytes))
let downloader = ReportDownloader(
    session: server.session(),
    folder: temporaryFolder
)

let savedFile = try await downloader.download(quarter: 3)

#expect(try Data(contentsOf: savedFile) == reportBytes)
```

### Test a progress bar

This delegate gives a progress bar the part of the file that has arrived, from 0 to 1:

```swift
final class DownloadProgress: NSObject,
    URLSessionDownloadDelegate
{
    let fractions: AsyncStream<Double>
    private let newFraction: AsyncStream<Double>.Continuation

    override init() {
        (fractions, newFraction) = AsyncStream.makeStream()
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let written = Double(totalBytesWritten)
        let total = Double(totalBytesExpectedToWrite)
        newFraction.yield(written / total)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        newFraction.finish()
    }
}
```

A body in parts reaches it as progress. The total comes from the `Content-Length` the server adds to every answer whose body it knows up front, so the download advances to its total:

```swift
let reportParts = [
    Data("quarterly ".utf8),
    Data("report".utf8),
]
server.route(.get, "/reports/q3.pdf")
    .willReturn(.parts(reportParts))
let progress = DownloadProgress()
let session = URLSession(
    configuration: server.configuration(),
    delegate: progress,
    delegateQueue: nil
)
defer {
    session.invalidateAndCancel()
}
session.downloadTask(with: reportAddress).resume()

// `var` because each step adds to it.
var shownFractions: [Double] = []
for await fraction in progress.fractions {
    shownFractions.append(fraction)
}

#expect(shownFractions == shownFractions.sorted())
#expect(shownFractions.last == 1)
```

Apple platforms report progress from time to time, so one step can hold more than one part: check that progress grows and ends at the total, not the size of each step.

Which calls get progress, and who removes the file, differs by platform: see <doc:WhatDiffersByPlatform>.

## See Also

- <doc:TestABodyThatArrivesInParts>
- ``StubResponse/data(_:status:headers:)``
