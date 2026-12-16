//
//  DecimalText.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A JSON number's exact value, as its significant digits and a power of ten, so two numbers
/// written differently, such as `10`, `1e1` and `10.0`, compare equal without going through a
/// `Double`, which would make two ids above 2^53 that differ in their last digit equal.
struct DecimalText: Equatable {
    /// Whether the number is below zero; never for zero, so `-0` equals `0`.
    let isNegative: Bool

    /// The digits without the zeros before and after them, such as `"125"` for `0.1250`; empty
    /// for zero.
    let digits: String

    /// The power of ten the digits are multiplied by, such as `-3` for `0.1250`; `0` for zero.
    let exponent: Int

    /// The value of `text`, or `nil` when it isn't a JSON number or its exponent doesn't fit an
    /// `Int`.
    init?(_ text: String) {
        guard JSONReader.isNumber(text) else {
            return nil
        }
        let mantissaAndExponent = text.split(maxSplits: 1) { character in character == "e" || character == "E" }
        let wholeAndFraction = mantissaAndExponent[0].split(separator: ".", maxSplits: 1)
        let fraction = wholeAndFraction.count > 1 ? wholeAndFraction[1] : ""
        let leadingTrimmed = (wholeAndFraction[0] + fraction).drop { character in character == "-" || character == "0" }
        let trailingZeros = leadingTrimmed.reversed().prefix { character in character == "0" }.count
        let digits = String(leadingTrimmed.dropLast(trailingZeros))
        let writtenExponent = digits.isEmpty || mantissaAndExponent.count == 1 ? 0 : Int(mantissaAndExponent[1])
        let shifted = writtenExponent?.addingReportingOverflow(trailingZeros - fraction.count)
        guard let shifted, !shifted.overflow else {
            return nil
        }
        self.isNegative = !digits.isEmpty && text.hasPrefix("-")
        self.digits = digits
        self.exponent = digits.isEmpty ? 0 : shifted.partialValue
    }

    /// Whether the numbers written as `left` and `right` have the same value; when `left` isn't a
    /// JSON number, whether the two texts are the same.
    static func sameNumber(_ left: String, _ right: String) -> Bool {
        let leftValue = DecimalText(left)
        return leftValue != nil ? leftValue == DecimalText(right) : left == right
    }
}
