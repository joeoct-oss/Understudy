//
//  TaskRecords.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Whether `task` takes its body in one piece when it ends, as `data(for:)` and a completion
/// handler do, so the parts of a body must reach it joined. Call it on the task's queue.
///
/// On Linux, Foundation up to 6.4 gives such a task only the last part the stub sends: it keeps
/// each part in place of the one before. So the stub sends it the parts joined. The kind of reader
/// is in the session's record of the task, which Foundation doesn't make public, so this reads it
/// by reflection, on the task's queue, the only one that changes the record. It gives `false` if a
/// later Foundation renames it, so the parts go one by one, which a Foundation that keeps every
/// part reads whole. Apple's loading system keeps every part, so there it is always `false`.
func takesBodyWhole(_ task: URLSessionTask?) -> Bool {
    #if canImport(FoundationNetworking)
        return readerKind(of: task)?.name.hasPrefix("dataCompletionHandler") ?? false
    #else
        return false
    #endif
}

/// The download delegate Linux's own loader would tell about `task`'s progress, with the session
/// it is told through, or `nil` when it would tell no one. Call it on the task's queue.
///
/// On Linux, Foundation passes a stub's parts only to a data delegate, so the stub tells a
/// download's delegate itself, as Foundation's own loader would: the session's delegate when the
/// task has neither a completion handler nor a delegate of its own; the delegate given to
/// `download(for:delegate:)`, which Foundation records beside the completion it makes; and no one
/// when the task has a completion handler alone, even with a session delegate. The record is read
/// by reflection, as ``takesBodyWhole(_:)`` reads it, and a later Foundation that renames it gives
/// `nil`, so no progress, never a wrong delegate. Apple's loading system tells the delegate
/// itself, so there it is always `nil`.
func downloadProgressTarget(of task: URLSessionTask?) -> DownloadProgressTarget? {
    #if canImport(FoundationNetworking)
        let kind = readerKind(of: task)
        let session = kind?.session
        // The delegate is the last value the kind holds; a completion handler alone holds none.
        let ownDelegate = kind?.values.last.flatMap(presentValue(of:))
        let isSessionDelegate = kind?.name == "callDelegate"
        let isOwnDelegate = kind?.name == "downloadCompletionHandlerWithTaskDelegate"
        let delegate = isSessionDelegate ? session?.delegate : isOwnDelegate ? ownDelegate : nil
        let downloadDelegate = delegate as? any URLSessionDownloadDelegate
        let downloadTask = task as? URLSessionDownloadTask
        return session.flatMap { taskSession in
            downloadDelegate.flatMap { reader in
                downloadTask.map { download in
                    DownloadProgressTarget(session: taskSession, delegate: reader, task: download)
                }
            }
        }
    #else
        return nil
    #endif
}

/// Who is told a download's progress, and through which session and task.
///
/// Conformances:
/// - `@unchecked Sendable`, so the session's delegate queue can take it: its fields are constants,
///   and the delegate is called only on that queue, as Foundation calls it. A session, a delegate
///   and a task aren't `Sendable` in every SDK this supports, so the checked form doesn't compile.
struct DownloadProgressTarget: @unchecked Sendable {
    /// The session the delegate is told through.
    let session: URLSession

    /// The delegate.
    let delegate: any URLSessionDownloadDelegate

    /// The download.
    let task: URLSessionDownloadTask

    /// Tells the delegate, on the session's delegate queue, that `written` bytes were written,
    /// `totalWritten` so far, of `expected`, or -1 when the total isn't known.
    func tell(written: Int64, totalWritten: Int64, expected: Int64) {
        session.delegateQueue.addOperation { [self] in
            #if canImport(FoundationNetworking)
                delegate.urlSession(
                    session,
                    downloadTask: task,
                    didWriteData: written,
                    totalBytesWritten: totalWritten,
                    totalBytesExpectedToWrite: expected
                )
            #else
                // On Apple platforms the method is an optional Objective-C requirement. The stub
                // tells no one there, as `downloadProgressTarget(of:)` gives `nil`, but it still
                // compiles.
                delegate.urlSession?(
                    session,
                    downloadTask: task,
                    didWriteData: written,
                    totalBytesWritten: totalWritten,
                    totalBytesExpectedToWrite: expected
                )
            #endif
        }
    }
}

#if canImport(FoundationNetworking)
    /// The kind of reader `task`'s session records for it, by its case name, with the values the
    /// case holds and the session, or `nil` where the record can't be read. Call it on the task's
    /// queue, the only one that changes the record.
    private func readerKind(of task: URLSessionTask?) -> ReaderKind? {
        let session = task.flatMap { loadingTask in storedValue(named: "session", in: loadingTask) }
        let registry = session.flatMap { taskSession in storedValue(named: "taskRegistry", in: taskSession) }
        let readerKinds = registry.flatMap { taskRegistry in storedValue(named: "behaviours", in: taskRegistry) }
        let readerKind = task.flatMap { loadingTask in (readerKinds as? [Int: Any])?[loadingTask.taskIdentifier] }
        let payload = readerKind.flatMap { kind in Mirror(reflecting: kind).children.first }
        let values = payload.map { held in Mirror(reflecting: held.value).children.map(\.value) } ?? []
        let name = readerKind.map { kind in payload?.label ?? "\(kind)" }
        return name.map { kindName in ReaderKind(name: kindName, values: values, session: session as? URLSession) }
    }

    /// The kind of reader a session records for a task, read by reflection.
    private struct ReaderKind {
        /// The kind's case name, such as `callDelegate`.
        let name: String

        /// The values the case holds, in order.
        let values: [Any]

        /// The session that records it, or `nil` where it can't be read.
        let session: URLSession?
    }

    /// The stored property `name` of `instance`, looked up through its class and superclasses and
    /// unwrapped if it is an optional, or `nil` where it has none.
    func storedValue(named name: String, in instance: Any) -> Any? {
        let classMirrors = sequence(first: Mirror(reflecting: instance), next: \.superclassMirror)
        let property = classMirrors.lazy.flatMap(\.children).first { child in child.label == name }
        return property.flatMap { found in presentValue(of: found.value) }
    }

    /// `value`, unwrapped if it is an optional, or `nil` when it is an empty one.
    private func presentValue(of value: Any) -> Any? {
        let valueMirror = Mirror(reflecting: value)
        return valueMirror.displayStyle == .optional ? valueMirror.children.first?.value : value
    }
#endif
