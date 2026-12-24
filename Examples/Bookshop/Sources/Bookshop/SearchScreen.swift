//
//  SearchScreen.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The search field and the list under it.
@MainActor
public final class SearchScreen {
    /// What the list shows.
    ///
    /// Conformances:
    /// - `Equatable`, so the view redraws only when it changes.
    public enum State: Equatable {
        /// Nothing searched yet.
        case empty
        /// A search is on its way.
        case searching
        /// The books found, which may be none.
        case found([Book])
        /// The search failed.
        case failed
    }

    // `var` because typing changes it.
    /// What the reader typed last.
    public private(set) var text: String
    // `var` because each search changes it.
    /// What the list shows now.
    public private(set) var state: State

    private let search: any BookSearch
    private let clock: any Clock<Duration>
    // `var` because each search takes the next number.
    private var latestSearch: Int

    /// Makes the screen with the search it asks.
    public init(search: any BookSearch, clock: any Clock<Duration> = ContinuousClock()) {
        text = ""
        state = .empty
        latestSearch = 0
        self.search = search
        self.clock = clock
    }

    /// Searches once the reader stops typing for 300 milliseconds. A newer text replaces this
    /// one, even when this one's answer comes later.
    public func type(_ text: String) async {
        self.text = text
        latestSearch += 1
        let number = latestSearch
        do {
            try await clock.sleep(for: .milliseconds(300))
        } catch {
            // The sleep only throws when the screen cancels this search, so nothing is left to do.
            return
        }
        guard number == latestSearch else {
            return
        }
        state = .searching
        let result = await result(for: text)
        guard number == latestSearch else {
            return
        }
        state = result
    }

    private func result(for text: String) async -> State {
        do {
            let books = try await search.books(matching: text)
            return .found(books)
        } catch {
            return .failed
        }
    }
}
