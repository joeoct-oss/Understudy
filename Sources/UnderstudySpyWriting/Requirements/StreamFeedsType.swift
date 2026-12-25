//
//  StreamFeedsType.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// The type of the list that keeps the feeds of a requirement returning `type`, such as
    /// `Understudy.StreamFeeds<Understudy.StreamFeed<Int>>` for `AsyncStream<Int>`; `nil` for any
    /// type but an `AsyncStream` and an `AsyncThrowingStream` that fails with `any Error`, the
    /// only two a feed can make. An optional stream is neither, so its spy still starts with
    /// `nil`. A macro can't look a name up, so a type of the user's own named `AsyncStream` counts
    /// too, unless it is written with its module.
    static func streamFeedsType(for type: TypeSyntax) -> String? {
        let modules: Set = ["Swift", "_Concurrency"]
        let kind: String
        let element: TypeSyntax
        if let stream = standardGeneric("AsyncStream", in: type, from: modules), stream.count == 1 {
            (kind, element) = (GeneratedName.streamFeed, stream[0])
        } else if let stream = standardGeneric("AsyncThrowingStream", in: type, from: modules),
            stream.count == 2, Effects.untypedErrors.contains(stream[1].trimmedDescription)
        {
            (kind, element) = (GeneratedName.throwingStreamFeed, stream[0])
        } else {
            return nil
        }
        return "\(GeneratedName.streamFeeds)<\(kind)<\(element.trimmedDescription)>>"
    }
}
