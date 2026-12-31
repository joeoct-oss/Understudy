//
//  WeatherTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Testing
import Understudy

@Suite struct WeatherTests {
    @Test("With Approachable Concurrency on, a written spy's static and instance functions answer and record")
    func spyAnswersWithApproachableConcurrency() async throws {
        try await WeatherServiceSpy.withFreshSpies {
            WeatherServiceSpy.unitSpy.willReturn("°C")
            let service = WeatherServiceSpy()
            service.temperatureSpy.willReturn(31)
            let cities = ["Cairo"]

            let temperature = try await service.temperature(in: "Cairo")

            #expect(WeatherServiceSpy.unit() == "°C")
            #expect(temperature == 31)
            #expect(service.temperatureSpy.calls == cities)
        }
    }

    @Test("With Approachable Concurrency on, a main-actor protocol's written spy keeps its identity")
    @MainActor
    func mainActorSpyWorksWithApproachableConcurrency() {
        let list = CityListSpy()

        list.add("Cairo")

        #expect(list.addSpy.callCount == 1)
        #expect(list != CityListSpy())
    }
}
