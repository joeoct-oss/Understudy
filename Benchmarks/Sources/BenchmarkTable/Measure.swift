//
//  Measure.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Runs a benchmark and reports it as one row of the table: its median and range over
/// ``runs`` runs, after ``warmUps`` runs that aren't kept.
///
/// Each row is printed, and also added to the file `BENCHMARK_TABLE` names, when it is set, so
/// `scripts/benchmark.sh` can gather the rows of every benchmark into one table.
package enum Measure {
    /// What a row of the table names, and the unit of its times: "ns", "µs" or "ms".
    package struct Row {
        let area: String
        let name: String
        let unit: String

        /// The row of `area` called `name`, in `unit`.
        package init(_ area: String, _ name: String, unit: String) {
            self.area = area
            self.name = name
            self.unit = unit
        }
    }

    /// The runs kept for each row. A comparison repeats each benchmark itself, so it asks for
    /// fewer.
    static let runs = setting("BENCHMARK_RUNS") ?? 10

    /// The runs before them that warm up caches and allocators, and aren't kept.
    static let warmUps = setting("BENCHMARK_WARM_UPS") ?? 2

    /// Every run of a benchmark, those that warm up included.
    package static let passes = warmUps + runs

    /// The clock every benchmark is timed with.
    static let clock = ContinuousClock()

    /// Guards the table file, which rows from several suites may write at once.
    private static let lock = NSLock()

    /// Times `body`, which does `count` operations, ``warmUps`` plus ``runs`` times, and reports
    /// the time each operation took, in `unit`: "ns", "µs" or "ms".
    package static func time(
        _ area: String,
        _ name: String,
        count: Int,
        unit: String,
        _ body: () async throws -> Void
    ) async rethrows {
        // `var` because each kept run adds its time.
        var times: [Double] = []
        for run in 0..<passes {
            let elapsed = try await duration(of: body)
            if run >= warmUps {
                times.append(scaled(elapsed, to: unit) / Double(count))
            }
        }
        report(area: area, name: name, unit: unit, times: times.sorted())
    }

    /// Times `body` as ``time(_:_:count:unit:_:)`` does, and in each run `floor` too: the same work
    /// without Understudy. Reports both, the floor's row under the same name and "floor". The two
    /// take turns, so a machine that slows down slows both.
    package static func timeOverFloor(
        _ row: Row,
        count: Int,
        floor: () async throws -> Void,
        _ body: () async throws -> Void
    ) async rethrows {
        // `var` because each kept run adds its time.
        var times: [Double] = []
        // `var` because each kept run adds the floor's time.
        var floors: [Double] = []
        for run in 0..<passes {
            let floorElapsed = try await duration(of: floor)
            let elapsed = try await duration(of: body)
            if run >= warmUps {
                floors.append(scaled(floorElapsed, to: row.unit) / Double(count))
                times.append(scaled(elapsed, to: row.unit) / Double(count))
            }
        }
        report(area: row.area, name: row.name, unit: row.unit, times: times.sorted())
        report(area: row.area, name: "\(row.name), floor", unit: row.unit, times: floors.sorted())
    }

    /// Times `body` once, for what only the first run of a process shows, and reports that time.
    /// `scripts/benchmark.sh` starts a process for each sample and makes one row of them.
    package static func sample(
        _ area: String,
        _ name: String,
        unit: String,
        _ body: () async throws -> Void
    ) async rethrows {
        let elapsed = try await duration(of: body)
        let times = [scaled(elapsed, to: unit)]
        report(area: area, name: name, unit: unit, times: times)
    }

    /// The time `body` takes.
    private static func duration(of body: () async throws -> Void) async rethrows -> Duration {
        let start = clock.now
        try await body()
        return clock.now - start
    }

    /// The number the environment variable `name` holds, when it holds one.
    private static func setting(_ name: String) -> Int? {
        ProcessInfo.processInfo.environment[name].flatMap { value in Int(value) }
    }

    /// `duration` in `unit`: "ns", "µs" or "ms".
    private static func scaled(_ duration: Duration, to unit: String) -> Double {
        let (seconds, attoseconds) = duration.components
        let nanoseconds = Double(seconds) * 1e9 + Double(attoseconds) / 1e9
        switch unit {
        case "ns":
            return nanoseconds
        case "µs":
            return nanoseconds / 1e3
        default:
            return nanoseconds / 1e6
        }
    }

    /// Prints the row for sorted `times`, and adds it to the table file when there is one.
    private static func report(area: String, name: String, unit: String, times: [Double]) {
        let middle = times.count / 2
        let median = times.count.isMultiple(of: 2) ? (times[middle - 1] + times[middle]) / 2 : times[middle]
        let range = "\(format(times[0]))–\(format(times[times.count - 1]))"
        let row = "| \(area) | \(name) | \(format(median)) | \(range) | \(unit) |"
        print(row)
        guard let path = ProcessInfo.processInfo.environment["BENCHMARK_TABLE"] else {
            return
        }
        lock.withLock {
            guard let file = FileHandle(forWritingAtPath: path) else {
                return
            }
            file.seekToEndOfFile()
            file.write(Data((row + "\n").utf8))
            file.closeFile()
        }
    }

    /// `value` with three significant figures, so small and large times read alike.
    private static func format(_ value: Double) -> String {
        let format =
            switch value {
            case ..<10:
                "%.2f"
            case ..<100:
                "%.1f"
            default:
                "%.0f"
            }
        return String(format: format, value)
    }
}
