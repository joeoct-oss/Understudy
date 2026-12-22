//
//  VaultStore.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
protocol VaultStore: Sendable {
    func open(_ code: Int) -> Bool
}
