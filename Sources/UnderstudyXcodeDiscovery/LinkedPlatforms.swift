//
//  LinkedPlatforms.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The platforms a test target links a module for: every one, unless the project file gives the
/// link a filter, as Xcode does when the Filters column names some.
enum LinkedPlatforms {
    /// The link has no filter.
    case every
    /// The link's filter, as `#if` conditions, any of which lets the module in.
    case matching(Set<String>)
    /// The link's filter names a platform with no condition here.
    case unreadable

    /// The `#if` condition of each name Xcode writes in a filter. Xcode counts Mac Catalyst apart
    /// from iOS, and Swift's `os(iOS)` doesn't.
    private static let conditions = [
        "ios": "(os(iOS) && !targetEnvironment(macCatalyst))",
        "maccatalyst": "targetEnvironment(macCatalyst)",
        "macos": "os(macOS)",
        "tvos": "os(tvOS)",
        "watchos": "os(watchOS)",
        "xros": "os(visionOS)",
    ]

    /// The `#if` condition code that imports the module needs, or none when it needs none.
    var condition: String? {
        guard case .matching(let conditions) = self else {
            return nil
        }
        return conditions.sorted().joined(separator: " || ")
    }

    /// Whether the filter can't be written as a condition.
    var isUnreadable: Bool {
        guard case .unreadable = self else {
            return false
        }
        return true
    }

    /// The platforms of `link`, an entry of a link phase or a target's dependency.
    init(of link: ProjectObject) {
        // Xcode keeps the platforms in a list, or iOS or Mac Catalyst alone in a field of its own.
        let names = link.list("platformFilters") + [link.text("platformFilter")].compactMap(\.self)
        let conditions = names.compactMap { name in Self.conditions[name] }
        guard !names.isEmpty else {
            self = .every
            return
        }
        self = conditions.count == names.count ? .matching(Set(conditions)) : .unreadable
    }

    /// The platforms any of `links` lets a module in on: every one when there is no link to say
    /// otherwise.
    init(ofAny links: [Self]) {
        guard let first = links.first else {
            self = .every
            return
        }
        self = links.dropFirst().reduce(first) { all, link in all.or(link) }
    }

    /// The platforms of this link or of `other`.
    private func or(_ other: Self) -> Self {
        switch (self, other) {
        case (.every, _), (_, .every):
            .every
        case (.unreadable, _), (_, .unreadable):
            .unreadable
        case (.matching(let own), .matching(let others)):
            .matching(own.union(others))
        }
    }
}
