//
//  SampleProjectTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// Two projects as Xcode writes them, with an app, two frameworks and a test target that runs in
/// the app, links both frameworks and links two local packages and two remote ones.
@Suite("A project file leads from a test target to the modules it tests")
struct SampleProjectTests {
    @Test(
        "Its app, its frameworks and its local packages are found, with groups and with synced folders",
        arguments: ["Classic", "Synced"]
    )
    func modulesAreFound(name: String) throws {
        let samples = try #require(Bundle.module.url(forResource: "Samples", withExtension: nil))
        let folder = samples.appendingPathComponent(name)
        let targets = [
            "\(name)App": ["\(name)App/Router.swift"],
            "Vault": ["Vault/Nested/VaultStore.swift"],
            "Sensors": ["Sensors/Thermometer.swift"],
            "\(name)Tests": ["\(name)Tests/SampleTests.swift"],
        ]
        let swiftFiles = targets.mapValues { files in files.map(folder.appendingPathComponent) }

        let tested = try XcodeTestedModules(
            of: "\(name)Tests",
            in: folder.appendingPathComponent("\(name).xcodeproj"),
            swiftFiles: swiftFiles
        )

        let expected = [
            "\(name)App: \(name)/\(name)App/Router.swift",
            "Vault: \(name)/Vault/Nested/VaultStore.swift",
            "Sensors: \(name)/Sensors/Thermometer.swift",
            "Domain: Packages/Domain/Sources/Domain/UserStorage.swift",
            "Profiles: Packages/Profiles/Code/Profiles/ProfileStore.swift",
        ]
        #expect(tested.list(from: samples) == expected)
        #expect(tested.warnings.isEmpty)
    }
}
