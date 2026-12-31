//
//  PublicMacroUses.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// ONLY A MAJOR VERSION MAY CHANGE OR REMOVE A LINE BELOW. A minor version only adds lines.
//
// Every public macro, with every argument label it has, as a user writes it. The tool that compares
// the public API with the latest release sees no macro, so this file does that job: a macro or a
// label that is renamed or removed stops its build, as it would stop a user's. The test beside it
// fails when a public macro has no use here.

import Understudy
import UnderstudySamples

@GenerateSpies
protocol Mailbox: Sendable {
    var owner: String { get }

    func send(_ letter: String) async throws
}

@GenerateSpies(
    forwardingTo: (any Mailbox).self
)
final class ForwardingMailboxSpy: Mailbox {
    @SpiedProperty var owner: String

    @Spied func send(_ letter: String) async throws
}

@Sample
struct Parcel {
    @SampleDefault("Cairo") let city: String
}

@Sample
enum Delivery {
    case waiting
    @SampleCase case delivered
}

@Sample
struct Weight {
    let grams: Int

    @SampleInit
    init(grams: Int) {
        self.grams = grams
    }

    init(kilograms: Int) {
        grams = kilograms * 1000
    }
}
