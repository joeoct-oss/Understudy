//
//  FilelessDownload.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Whether `task` is a download its session can give no file to when a stub serves it.
///
/// On Linux, Foundation finishes a download with the file its own loader wrote, which it keeps
/// in a record of the loader's that a `URLProtocol` can't write to. So a stub's download that ends
/// normally gets no file, and `download(for:)` and a download delegate stop the process there.
/// Apple's loading system writes the file itself from the body the stub gives, so there it is
/// always `false`.
func getsNoDownloadFile(_ task: URLSessionTask?) -> Bool {
    #if canImport(FoundationNetworking)
        return task is URLSessionDownloadTask
    #else
        return false
    #endif
}

/// How a download whose session gives it no file ends in place of finishing normally: the test is
/// told why, and the download fails with `URLError(.cannotCreateFile)`, so Foundation never looks
/// for the missing file.
///
/// Conformances:
/// - `Sendable`, so the task that answers the request can take it: it stores only a `Sendable`
///   closure.
struct FilelessEnd: Sendable {
    /// Tells the test why the download failed.
    let report: @Sendable () -> Void
}

/// How a body sent through a ``StubBodyStream`` ends when the test ends it normally: with the
/// response's scripted failure, if any, or as a fileless download ends, or else normally.
///
/// Conformances:
/// - `Sendable`, so the reader's callbacks can take it: it stores only a `URLError` and a
///   ``FilelessEnd``, both `Sendable`.
struct StreamEnding: Sendable {
    /// The error the body fails with when it ends normally, or `nil`.
    let scriptedFailure: URLError?

    /// How a download that gets no file ends, or `nil`.
    let filelessEnd: FilelessEnd?
}

/// Ends `request`'s body normally, or, with a `filelessEnd`, for a download that gets no file,
/// reports why and fails it. Call it inside the attempt's gate, so a download cancelled first,
/// whether its loading has stopped yet or not, gets neither the report nor the file error.
func endBody(of request: LoadingRequest, filelessEnd: FilelessEnd?) {
    let loading = request.loading
    guard let filelessEnd else {
        loading.client?.urlProtocolDidFinishLoading(loading)
        return
    }
    // A download cancelled before its loading stopped is ended by URLSession as cancelled, so
    // the stub neither reports it nor fails it as a file error.
    if !isCancelled(loading.task) {
        filelessEnd.report()
        loading.client?.urlProtocol(loading, didFailWithError: URLError(.cannotCreateFile))
    }
}
