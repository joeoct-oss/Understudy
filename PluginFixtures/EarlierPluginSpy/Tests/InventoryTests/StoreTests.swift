//
//  StoreTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Inventory
import Testing

@Suite struct StoreTests {
    @Test("A spy an earlier plugin writes replaces the one GenerateSpiesPlugin would write")
    func earlierPluginSpyIsKept() {
        let store = StoreSpy(stockCount: 3)

        #expect(store.count(of: "Lamp") == 3)
    }
}
