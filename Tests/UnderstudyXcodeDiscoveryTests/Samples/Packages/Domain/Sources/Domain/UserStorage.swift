//
//  UserStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
protocol UserStorage: Sendable {
    func user(named name: String) -> String?
}
