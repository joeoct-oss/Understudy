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
    @Test func thermometerSpyAnswers() async {
        let thermometer = ThermometerSpy(celsius: 21.5)

        #expect(await thermometer.celsius() == 21.5)
    }

    #if os(macOS)
        @Test func menuBarSpyRecordsWhatItShows() {
            let menuBar = MenuBarReadingSpy()

            menuBar.show(21.5)

            #expect(menuBar.showSpy.callCount == 1)
        }
    #endif
}
