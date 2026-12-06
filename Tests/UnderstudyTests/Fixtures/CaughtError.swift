//
//  CaughtError.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The error `body` throws when it is a `Failure`, or `nil` when it throws none or another one.
///
/// Swift 6.0's `#expect(throws:)` gives back nothing, where later versions give the error, so a
/// test that reads the error's properties catches it here, and works on every supported Swift.
func caughtError<Failure: Error, Value>(_ failureType: Failure.Type, from body: () throws -> Value) -> Failure? {
    do {
        _ = try body()
        return nil
    } catch {
        return error as? Failure
    }
}
