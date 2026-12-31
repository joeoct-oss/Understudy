//
//  SampleBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Testing
import UnderstudySamples

/// What making a sample costs beside the memberwise `init` a test would call without it.
@Suite("Samples", .serialized)
struct SampleBenchmarks {
    /// The values each run makes.
    private static let values = 10_000

    /// Times the memberwise `init` of a struct of 10 properties, and `sample()` beside it.
    @Test("A struct of 10 properties")
    func structOfTenProperties() async {
        await Measure.timeOverFloor(
            Measure.Row("Samples", "`sample()` on a struct of 10 properties", unit: "ns"),
            count: Self.values
        ) {
            for _ in 0..<Self.values {
                _ = Account(
                    name: "",
                    email: "",
                    city: "",
                    street: "",
                    age: 0,
                    visits: 0,
                    balance: 0,
                    isActive: false,
                    tags: [],
                    note: nil
                )
            }
        } _: {
            for _ in 0..<Self.values {
                _ = Account.sample()
            }
        }
    }

    /// Times a struct that holds one that holds the struct of 10 properties.
    @Test("A struct nested three levels deep")
    func nestedStruct() async {
        await Measure.time("Samples", "`sample()` nested three levels deep", count: Self.values, unit: "ns") {
            for _ in 0..<Self.values {
                _ = Region.sample()
            }
        }
    }

    /// Times a list of 100 samples, per sample.
    @Test("A list of 100 samples")
    func listOfSamples() async {
        await Measure.time("Samples", "`samples(100)`, per sample", count: Self.values, unit: "ns") {
            for _ in 0..<(Self.values / 100) {
                _ = Account.samples(100)
            }
        }
    }
}

/// A struct of 10 properties of the types models hold most.
@Sample
private struct Account {
    let name: String
    let email: String
    let city: String
    let street: String
    let age: Int
    let visits: Int
    let balance: Double
    let isActive: Bool
    let tags: [String]
    let note: String?
}

/// The second level.
@Sample
private struct Branch {
    let title: String
    let manager: Account
}

/// The first level.
@Sample
private struct Region {
    let title: String
    let branch: Branch
}
