//
//  ThermometerTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Sensors
import Testing
import Understudy

@Suite struct ThermometerTests {
    @Test("A protocol on every platform gets a spy that answers")
    func thermometerSpyAnswers() async {
        let thermometer = ThermometerSpy(celsius: 21.5)

        #expect(await thermometer.celsius() == 21.5)
    }

    #if os(macOS)
        @Test("A protocol under a platform's #if gets a spy on that platform")
        func menuBarSpyRecordsWhatItShows() {
            let menuBar = MenuBarReadingSpy()

            menuBar.show(21.5)

            #expect(menuBar.showSpy.callCount == 1)
        }
    #endif
}
