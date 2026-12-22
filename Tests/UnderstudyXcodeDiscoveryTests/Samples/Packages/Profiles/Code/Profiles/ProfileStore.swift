//
//  ProfileStore.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
protocol ProfileStore: Sendable {
    func profile(named name: String) -> String?
}
