//
//  LineEndingSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when a multiline string in its
/// protocol has a line ending from another system. This file holds those endings on purpose, one
/// after each protocol's opening quotes, so an editor must not change them. The
/// formatter would, so each protocol tells it to leave the declaration as it is.
@Suite("Generated doubles of protocols with line endings from other systems")
struct LineEndingSpyTests {
    @Test("A spy whose multiline @available message opens with a Windows line ending records calls")
    @available(*, deprecated)
    func windowsLineEndingSpyRecordsCalls() {
        let anchor = AnchorSpy()

        anchor.drop(depth: 12)

        let expectedDepths = [12]
        #expect(anchor.dropSpy.calls == expectedDepths)
    }

    @Test("A spy whose multiline @available message opens with a lone carriage return records calls")
    @available(*, deprecated)
    func carriageReturnSpyRecordsCalls() {
        let winch = WinchSpy()

        winch.wind(turns: 6)

        let expectedTurns = [6]
        #expect(winch.windSpy.calls == expectedTurns)
    }
}

// swift-format-ignore
/// An anchor whose requirement is deprecated with a message that opens with a Windows line ending.
@GenerateSpies
private protocol Anchor {
    @available(
        *,
        deprecated,
        message: """
            Sound the depth first.
            """
    )
    func drop(depth: Int)
}

// swift-format-ignore
/// A winch whose requirement is deprecated with a message that opens with a lone carriage return.
@GenerateSpies
private protocol Winch {
    @available(
        *,
        deprecated,
        message: """            Let the rope out first.
            """
    )
    func wind(turns: Int)
}
