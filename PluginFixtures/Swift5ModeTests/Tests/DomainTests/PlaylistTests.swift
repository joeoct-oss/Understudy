//
//  PlaylistTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Testing
import Understudy

@Suite struct PlaylistTests {
    @Test("In Swift 5 mode, a written spy answers and records")
    func spyAnswersInSwift5Mode() async throws {
        let store = PlaylistStoreSpy()
        let songs = ["Lamma Bada"]
        let names = ["Evening"]
        store.songsSpy.willReturn(songs)

        #expect(try await store.songs(in: "Evening") == songs)
        #expect(store.songsSpy.calls == names)
    }

    @Test("In Swift 5 mode, a main-actor protocol's written spy works on the main actor")
    @MainActor
    func mainActorSpyWorksInSwift5Mode() {
        let screen = PlayerScreenSpy(title: "Nothing playing")
        let shownSongs = ["Lamma Bada"]

        screen.show("Lamma Bada")

        #expect(screen.title == "Nothing playing")
        #expect(screen.showSpy.calls == shownSongs)
    }
}
