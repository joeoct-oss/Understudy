//
//  ModuleScan+StepsAside.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension ModuleScan {
    /// The remark at `place` that the test target declares `spy`'s class by hand under the
    /// conditions `handWritten`, so the written one steps aside there; `nil` when it doesn't.
    private static func handWrittenRemark(
        for spy: ProtocolSpy,
        at place: SourcePlace,
        compiledUnder handWritten: [String]
    ) -> SpyProblem? {
        guard !handWritten.isEmpty else {
            return nil
        }
        let message =
            "the test target declares '\(spy.spyName)' under `#if \(handWritten.joined(separator: "` or `#if "))`, "
            + "so the spy for '\(spy.name)' is written only where that one isn't"
        return SpyProblem(.remark, at: place, message)
    }

    /// The remark at `place` that `spy`'s protocol has `@GenerateSpies` under the conditions
    /// `macroWritten`, so the written spy steps aside there; `nil` when it has none under `#if`.
    private static func macroRemark(
        for spy: ProtocolSpy,
        at place: SourcePlace,
        compiledUnder macroWritten: [String]
    ) -> SpyProblem? {
        guard !macroWritten.isEmpty else {
            return nil
        }
        let message =
            "'\(spy.name)' has @GenerateSpies under `#if \(macroWritten.joined(separator: "` or `#if "))`, "
            + "so `\(SpyMarker.text)` writes its spy only where that condition doesn't hold"
        return SpyProblem(.remark, at: place, message)
    }

    /// The conditions `spy` is written under, `protocolConditions` with each place another spy
    /// takes its place left out, and a remark at `place` for each: where the test target declares
    /// it by hand, and where `@GenerateSpies` under `#if` writes it.
    func stepsAside(
        _ spy: ProtocolSpy,
        compiledUnder protocolConditions: CompilationConditions,
        at place: SourcePlace
    ) -> (CompilationConditions, [SpyProblem]) {
        let handWritten = declaredNames.conditional[spy.spyName] ?? []
        let macroWritten = MarkedProtocolFinder.generateSpiesConditions(in: spy.declaration.attributes)
        let conditions = CompilationConditions(
            clauses: protocolConditions.clauses
                + (handWritten + macroWritten).map { condition in "!(\(condition))" }
        )
        let remarks = [
            Self.handWrittenRemark(for: spy, at: place, compiledUnder: handWritten),
            Self.macroRemark(for: spy, at: place, compiledUnder: macroWritten),
        ]
        return (conditions, remarks.compactMap(\.self))
    }

    /// Whether `@GenerateSpies` under `#if`, with any spy the test target declares under `#if`,
    /// gives the protocol `declaration` a spy in every build it is compiled in under `clauses`,
    /// such as `@GenerateSpies` in both an `#if FEATURE` and its `#else`: the spy written there
    /// would step aside everywhere, so none is.
    func isSpiedByMacroEverywhere(
        _ declaration: ProtocolDeclSyntax,
        spyName: String,
        compiledUnder clauses: [String]
    ) -> Bool {
        let macroWritten = MarkedProtocolFinder.generateSpiesConditions(in: declaration.attributes)
        guard !macroWritten.isEmpty else {
            return false
        }
        let handWritten = declaredNames.conditional[spyName] ?? []
        let alternatives = (macroWritten + handWritten).map { condition in
            let clause = [condition]
            return CompilationConditions.conjuncts(of: clause)
        }
        return CompilationConditions.alternatives(alternatives, cover: CompilationConditions.conjuncts(of: clauses))
    }
}
