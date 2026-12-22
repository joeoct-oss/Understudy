//
//  Settings.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// What the reader chose in the settings.
public protocol Settings: AnyObject {
    /// The currency's sign, such as "€".
    var currency: String { get set }
}
