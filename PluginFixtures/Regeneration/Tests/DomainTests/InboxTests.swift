//
//  InboxTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Catalog
import Domain
import Testing
import Understudy

@Suite struct InboxTests {
    @Test("The spy follows the module's protocol as it changes")
    func inboxSpyAnswers() {
        let inbox = InboxSpy(unreadCount: 3)

        #expect(inbox.unreadCount() == 3)
    }

    @Test("The other module's spy answers too")
    func shelfSpyAnswers() {
        let shelf = ShelfSpy(bookCount: 5)

        #expect(shelf.bookCount() == 5)
    }
}
