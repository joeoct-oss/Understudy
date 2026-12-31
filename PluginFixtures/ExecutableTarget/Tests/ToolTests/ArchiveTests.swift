//
//  ArchiveTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Testing
import Understudy

@Suite struct ArchiveTests {
    @Test("A library's protocol gets its spy beside executable targets the plugin doesn't read")
    func libraryStillGetsItsSpy() {
        let archive = ArchiveSpy()
        let files = ["export.csv"]

        archive.keep("export.csv")

        #expect(archive.keepSpy.calls == files)
    }
}
