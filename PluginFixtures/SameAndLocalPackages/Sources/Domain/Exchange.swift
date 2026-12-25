//
//  Exchange.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// Streams whose error is written with no `any`. Understudy's own tests turn on `ExistentialAny`,
// which warns about it.

// understudy:spy
/// An exchange whose streams can fail.
public protocol Exchange {
    /// The closing bells from now on, on every exchange.
    static func bells() -> AsyncThrowingStream<Int, Error>

    /// The trades from now on.
    func trades() -> AsyncThrowingStream<Int, Error>
    /// The offers from now on.
    func offers() -> AsyncThrowingStream<Int, Swift.Error>
}
