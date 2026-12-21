//
//  ScanResults.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A spy written for one marked protocol, and what its file needs.
struct WrittenSpy {
    /// Whether the protocol is public, so its spy goes in the file with a plain import.
    let isPublic: Bool
    /// The spy's code, under the protocol's conditions.
    let code: String
    /// The imports of the protocol's file.
    let imports: [MarkedProtocolFinder.Import]
    /// The parents the spy forwards to.
    let parents: [ModuleSpyList.Parent]
    /// The `#if` clauses the spy is written under.
    let conditions: CompilationConditions
}

/// What one file of the module gives.
struct FileScan {
    /// The spies written.
    let written: [WrittenSpy]
    /// The protocols marked.
    let marked: [ModuleSpyList.Marked]
    /// The marked protocols whose spy the test target declares by hand, somewhere.
    let replaced: [ModuleSpyList.Marked]
    /// The protocols with `@GenerateSpies`.
    let macroSpied: [String]
    /// The problems, in the order of their lines.
    let problems: [SpyProblem]
}

/// What one marked protocol gives: its spy, or why it has none.
struct ProtocolScan {
    /// Its spy, when one is written.
    let written: WrittenSpy?
    /// The protocol, when its spy is written, somewhere, or it can't have one.
    let marked: ModuleSpyList.Marked?
    /// The protocol, when the test target declares its spy by hand, somewhere.
    let replaced: ModuleSpyList.Marked?
    /// Why no spy, or a note on it.
    let problems: [SpyProblem]

    /// No spy, for the reason `problem` gives.
    static func problem(
        _ problem: SpyProblem,
        marked: ModuleSpyList.Marked? = nil,
        replaced: ModuleSpyList.Marked? = nil
    ) -> Self {
        let problems = [problem]
        return Self(written: nil, marked: marked, replaced: replaced, problems: problems)
    }
}
