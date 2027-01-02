//
//  ProfileName.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The name a user is shown by.
public struct ProfileName: Equatable, Sendable {
    /// The name as typed.
    public let text: String

    /// The name `text`.
    public init(_ text: String) {
        self.text = text
    }
}
