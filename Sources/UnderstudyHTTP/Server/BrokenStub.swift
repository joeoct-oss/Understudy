//
//  BrokenStub.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A stub a route's answer couldn't build, read from the error the answer threw: a value that
/// didn't encode (``StubEncodingFailed``), or a fixture file the name finds none of
/// (`FixtureNotFound`) or several of (`FixtureNameAmbiguous`). The ``StubServer`` reports it at
/// the line that wrote the stub, instead of taking it for the route's scripted answer.
///
/// Conformances:
/// - `Sendable`, so the route's task hands it to the server's problem log: it stores only a
///   string and a source location.
struct BrokenStub: Sendable {
    /// What went wrong, in words.
    let message: String

    /// The line of the test that wrote the stub.
    let sourceLocation: SourceLocation

    /// The broken stub `error` stands for, or `nil` when it is any other error, which is the
    /// route's answer.
    init?(_ error: any Error) {
        if let encodingFailure = error as? StubEncodingFailed {
            self.init(message: encodingFailure.description, sourceLocation: encodingFailure.sourceLocation)
        } else if let missingFixture = error as? FixtureNotFound {
            self.init(message: missingFixture.description, sourceLocation: missingFixture.sourceLocation)
        } else if let ambiguousFixture = error as? FixtureNameAmbiguous {
            self.init(message: ambiguousFixture.description, sourceLocation: ambiguousFixture.sourceLocation)
        } else {
            return nil
        }
    }

    /// Creates the broken stub with `message`, at `sourceLocation`.
    init(message: String, sourceLocation: SourceLocation) {
        self.message = message
        self.sourceLocation = sourceLocation
    }
}
