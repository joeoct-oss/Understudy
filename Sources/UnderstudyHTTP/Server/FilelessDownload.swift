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
