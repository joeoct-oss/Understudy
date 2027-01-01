//
//  ReceiptPrinterTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Testing
import Understudy

@Suite struct ReceiptPrinterTests {
    @Test("A test target that takes Understudy from a git address gets its module's spies")
    func remoteUnderstudyWritesSpies() throws {
        let printer = ReceiptPrinterSpy()
        printer.printReceiptSpy.willReturn(7)
        let totals = [250]

        #expect(try printer.printReceipt(for: 250) == 7)
        #expect(printer.printReceiptSpy.calls == totals)
    }
}
