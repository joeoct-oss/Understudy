//
//  SpyScanner.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftParser
import SwiftSyntax

/// Writes, for one module, the spies of the protocols marked `// understudy:spy`, with the same
/// code `@GenerateSpies` writes, for a test target that builds them without the module ever
/// importing Understudy. `understudy-spies write` runs it.
public enum SpyScanner {
    /// Whether spies are written `nonisolated`, so a test target whose default isolation is
    /// `MainActor` gets the same spy as any other: from Swift 6.2, the first Swift with default
    /// isolation. The tool is built by the toolchain that builds the test target, so this matches
    /// it.
    public static var writesNonisolatedSpies: Bool {
        #if compiler(>=6.2)
            true
        #else
            false
        #endif
    }

    /// The spies of `module`'s marked protocols in `sources`, leaving out a spy whose name the test
    /// target already declares, one of `declaredNames`, wherever it declares it.
    ///
    /// - Parameter nonisolated: whether a spy class is written `nonisolated`; by default,
    ///   ``writesNonisolatedSpies``.
    public static func spies(
        of module: String,
        in sources: [SpySource],
        skipping declaredNames: DeclaredTypeNames = [],
        nonisolated: Bool = writesNonisolatedSpies
    ) -> ModuleSpies {
        ModuleScan(module: module, declaredNames: declaredNames, nonisolated: nonisolated).spies(in: sources)
    }
}

/// A source file of the module, by its path and its text.
///
/// - `Sendable`: a scan's input can come from any task.
public struct SpySource: Sendable {
    /// The file's path, as messages name it.
    public let path: String
    /// The file's text.
    public let text: String

    /// The file at `path`, holding `text`.
    public init(path: String, text: String) {
        self.path = path
        self.text = text
    }
}

/// What a scan of one module writes: the generated files, the list `check` reads, and the
/// problems it found.
///
/// - `Sendable`: a result can cross to any task.
public struct ModuleSpies: Sendable {
    /// The spies of the public protocols, with a plain `import` of the module. Holds only a
    /// comment when there is none, since a build command always writes the files it names.
    public let publicSpies: String
    /// The spies of the internal and `package` protocols, with `@testable import`. Holds only a
    /// comment when there is none.
    public let internalSpies: String
    /// The protocols marked, their parents and the protocols `@GenerateSpies` writes spies for.
    public let list: ModuleSpyList
    /// The errors, warnings and remarks, in file order.
    public let problems: [SpyProblem]
}
