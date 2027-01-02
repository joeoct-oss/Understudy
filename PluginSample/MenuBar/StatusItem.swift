//
//  StatusItem.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import AppKit

// This framework is for the Mac only: the test target links it with a macOS filter, so the plugin
// writes this spy under `#if os(macOS)`, and the tests build for iOS too.

// understudy:spy
/// The app's item in the Mac's menu bar.
public protocol StatusItem: Sendable {
    /// Shows `title` in the menu bar, drawn in `color`.
    func show(_ title: String, in color: NSColor)
}
