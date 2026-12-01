//
//  SwiftLintSettingsProbe.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A throwaway file for the probe pull request of #212: each declaration breaks one setting
// that pull request changed, so the lint step must fail on each. Never merged.

// Breaks no_global_var.
var probeCounter = 0

enum ProbeShared {
    // Breaks no_static_stored_var, with a modifier after `static`.
    static nonisolated(unsafe) var cache: [String] = []
}

final class ProbeHolder {
    // Breaks stored_var_needs_reason, with a comment beside the var.
    private var label = "probe"  // a comment here used to hide the var
}

func probeCaseBody(_ number: Int) -> Int {
    switch number {
    case 0:
        let doubled = number * 2
        return doubled
    default:
        return number
    }
}

func probeLongBody() -> Int {
    var total = 0
    total += 1
    total += 2
    total += 3
    total += 4
    total += 5
    total += 6
    total += 7
    total += 8
    total += 9
    total += 10
    total += 11
    total += 12
    total += 13
    total += 14
    total += 15
    total += 16
    total += 17
    total += 18
    total += 19
    total += 20
    total += 21
    total += 22
    total += 23
    total += 24
    total += 25
    total += 26
    total += 27
    total += 28
    total += 29
    total += 30
    total += 31
    total += 32
    total += 33
    total += 34
    total += 35
    total += 36
    total += 37
    total += 38
    total += 39
    total += 40
    return total
}
