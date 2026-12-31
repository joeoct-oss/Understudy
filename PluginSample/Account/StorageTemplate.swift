//
//  StorageTemplate.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A file the framework copies into its bundle and never compiles. The plugin reads only what a
// target compiles: a spy for this protocol, which exists in no module, wouldn't build.

// understudy:spy
/// A storage to start from.
public protocol StorageTemplate {
    /// Keeps `text`.
    func keep(_ text: String)
}
