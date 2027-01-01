//
//  PropertySpy+Renamed.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

extension PropertySpy {
    /// The name of ``shouldForwardSet(of:)`` in 1.x.
    @available(*, unavailable, renamed: "shouldForwardSet(of:)")
    public func setIsForwarded(_: Value) -> Bool {
        fatalError("Renamed in 2.0.0")
    }
}
