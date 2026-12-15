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
        let session = task.flatMap { loadingTask in storedValue(named: "session", in: loadingTask) }
        let registry = session.flatMap { taskSession in storedValue(named: "taskRegistry", in: taskSession) }
        let readerKinds = registry.flatMap { taskRegistry in storedValue(named: "behaviours", in: taskRegistry) }
        let readerKind = task.flatMap { loadingTask in (readerKinds as? [Int: Any])?[loadingTask.taskIdentifier] }
        let kindName = readerKind.map { kind in Mirror(reflecting: kind).children.first?.label ?? "\(kind)" }
        return kindName?.hasPrefix("dataCompletionHandler") ?? false
    #else
        return false
    #endif
}

#if canImport(FoundationNetworking)
    /// The stored property `name` of `instance`, looked up through its class and superclasses and
    /// unwrapped if it is an optional, or `nil` where it has none.
    func storedValue(named name: String, in instance: Any) -> Any? {
        let classMirrors = sequence(first: Mirror(reflecting: instance), next: \.superclassMirror)
        let property = classMirrors.lazy.flatMap(\.children).first { child in child.label == name }
        let valueMirror = property.map { found in Mirror(reflecting: found.value) }
        let isOptional = valueMirror?.displayStyle == .optional
        return isOptional ? valueMirror?.children.first?.value : property?.value
    }
#endif
