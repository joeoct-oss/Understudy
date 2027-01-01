//
//  JSONFieldTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyHTTP

/// A `when:` condition reads one field of a JSON body by its path, without a `Decodable` type.
@Suite("A request's JSON body is read by field")
struct JSONFieldTests {
    typealias JSONValue = RecordedRequest.JSONValue

    /// A body with each kind of value, nested objects and arrays.
    static let profileBody = """
        {
          "user": {"name": "ada", "tags": ["admin", "beta"]},
          "items": [{"id": 7}],
          "count": 2, "ok": true, "off": false, "none": null, "ratio": 0.5, "empty": { }, "list": []
        }
        """

    /// Bodies that aren't JSON, each with a field `a` that a reader that accepted it would find.
    static let brokenBodies = [
        #"{"a":1} 2"#, #"{"a":1"#, #"{"a" 1}"#, #"{"a":}"#, #"{1:2,"a":1}"#, #"{"a":1,}"#,
        #"{"a":[1,]}"#, #"{"a":[1 2]}"#, #"{"a":[1"#, #"{"a":x}"#, #"{"a":tru}"#, #"{"a":nul}"#,
        #"{"a":01}"#, #"{"a":1.}"#, #"{"a":.5}"#, #"{"a":-}"#, #"{"a":1e}"#, #"{"a":1e+}"#, #"{"a":+1}"#,
        #"{"a":"open}"#, "{\"a\":\"line\u{1}break\"}", #"{"a":"\x"}"#, #"{"a":"\u12"}"#, #"{"a":"\u12"#,
        #"{"a":"\uZZZZ"}"#, #"{"a":"\uD800"}"#, #"{"a":"\uD800\u0041"}"#, #"{"a":"\uD800x"}"#,
        #"{"a":"\uDC00"}"#, #"{"a":"\"#,
    ]

    /// A recorded request with `text` as its body.
    func recorded(_ text: String) -> RecordedRequest {
        recorded(Data(text.utf8))
    }

    /// A recorded request with `body`.
    func recorded(_ body: Data) -> RecordedRequest {
        RecordedRequest(method: .post, url: testURL("https://api.example.com/login"), body: body)
    }

    @Test("A dot path reads nested objects and array elements, and a missing path is nil")
    func jsonFieldReadsADotPath() {
        let request = recorded(Self.profileBody)
        let emptyObject: JSONValue = [:]
        let emptyArray: JSONValue = []
        let user: JSONValue = ["name": "ada", "tags": ["admin", "beta"]]

        #expect(request.jsonField("user.name") == "ada")
        #expect(request.jsonField("user.tags.1") == "beta")
        #expect(request.jsonField("items.0.id") == 7)
        #expect(request.jsonField("count") == 2)
        #expect(request.jsonField("ok") == true)
        #expect(request.jsonField("off") == false)
        #expect(request.jsonField("none") == .null)
        #expect(request.jsonField("ratio") == 0.5)
        #expect(request.jsonField("empty") == emptyObject)
        #expect(request.jsonField("list") == emptyArray)
        #expect(request.jsonField("user") == user)
        #expect(request.jsonField("user.missing") == nil)
        #expect(request.jsonField("items.1") == nil)
        #expect(request.jsonField("items.first") == nil)
        #expect(request.jsonField("items.+0") == nil)
        #expect(request.jsonField("items.-1") == nil)
        #expect(request.jsonField("count.digits") == nil)
    }

    @Test("The variadic form takes one key per level, so a key can hold a dot")
    func jsonFieldTakesOneKeyPerLevel() {
        let request = recorded(#"{"headers": {"x.trace": "abc"}, "grid": [[1, 2]]}"#)

        #expect(request.jsonField("headers", "x.trace") == "abc")
        #expect(request.jsonField("headers.x.trace") == nil)
        #expect(request.jsonField("grid", "0", "1") == 2)
    }

    @Test("A body that isn't JSON reads as nil, never a crash", arguments: brokenBodies)
    func jsonFieldOfNonJSONIsNil(body: String) {
        #expect(recorded(body).jsonField("a") == nil)
    }

    @Test("An empty body, plain text and bytes that aren't UTF-8 read as nil")
    func jsonFieldOfNonTextIsNil() {
        let notUTF8 = Data(#"{"a":""#.utf8) + Data([0xFF]) + Data(#""}"#.utf8)

        #expect(recorded(Data()).jsonField("a") == nil)
        #expect(recorded("a").jsonField("a") == nil)
        #expect(recorded(notUTF8).jsonField("a") == nil)
    }

    @Test("Arrays and objects nest up to 512 deep, and a deeper body reads as nil")
    func nestingDeeperThanTheLimitIsNil() {
        let deepest = #"{"a":"# + String(repeating: "[", count: 511) + String(repeating: "]", count: 511) + "}"
        let tooDeepArray = #"{"a":"# + String(repeating: "[", count: 512) + String(repeating: "]", count: 512) + "}"
        let tooDeepObject =
            #"{"a":"# + String(repeating: "[", count: 511) + "{ }" + String(repeating: "]", count: 511) + "}"

        #expect(recorded(deepest).jsonField("a") != nil)
        #expect(recorded(tooDeepArray).jsonField("a") == nil)
        #expect(recorded(tooDeepObject).jsonField("a") == nil)
    }

    @Test("A string's escapes are undone, surrogate pairs included")
    func stringEscapesAreUndone() {
        let request = recorded(#" {"a" : "q\" b\\ s\/ \b\f\n\r\t \u00e9 \ud83d\ude00 \u20AC"} "# + "\n\t\r")

        #expect(request.jsonField("a") == "q\" b\\ s/ \u{8}\u{C}\n\r\t é 😀 €")
    }

    @Test("A byte order mark at the start of a string or a key is kept as text")
    func byteOrderMarkInAStringIsKept() {
        let request = recorded(#"{"a": "\uFEFFx", "\uFEFFkey": 1}"#)

        #expect(request.jsonField("a") == "\u{FEFF}x")
        #expect(request.jsonField("\u{FEFF}key") == 1)
        #expect(request.jsonField("key") == nil)
    }

    @Test("Text beyond ASCII is kept as it is, next to escapes and on its own")
    func textBeyondASCIIIsKept() {
        let request = recorded(#"{"plain": "é 😀 €", "mixed": "é\n😀\u00e9 end", "😀": 1, "mark": "\#u{FEFF}x"}"#)

        #expect(request.jsonField("plain") == "é 😀 €")
        #expect(request.jsonField("mixed") == "é\n😀é end")
        #expect(request.jsonField("😀") == 1)
        #expect(request.jsonField("mark") == "\u{FEFF}x")
    }

    @Test("A request asked again, or copied, gives the same fields")
    func fieldsReadAgainAreTheSame() {
        let request = recorded(#"{"a": {"b": 1}, "c": [2]}"#)
        let broken = recorded(#"{"a": 1"#)
        let sentFields: [String: JSONValue] = ["a.b": 1, "c.0": 2]

        #expect(request.jsonField("a.b") == 1)
        let copy = request
        #expect(copy.jsonField("c.0") == 2)
        #expect(request.jsonField("a.b") == 1)
        #expect(copy.hasJSONBody(containing: sentFields))
        #expect(broken.jsonField("a") == nil)
        #expect(broken.jsonField("a") == nil)
    }

    @Test("Two dots in a row in a dot path name an empty key")
    func emptyPartOfADotPathIsAKey() {
        let request = recorded(#"{"user": {"": {"name": "ada"}, "name": "grace"}}"#)

        #expect(request.jsonField("user..name") == "ada")
        #expect(request.jsonField("user.name") == "grace")
    }

    @Test("A dot path splits only at a dot, even one a combining mark follows")
    func dotPathSplitsBeforeACombiningMark() {
        let request = recorded(#"{"a": {"\u0301b": 1}}"#)

        #expect(request.jsonField("a.\u{0301}b") == 1)
    }

    @Test("When a body repeats a key, the last value counts")
    func repeatedKeyKeepsTheLastValue() {
        #expect(recorded(#"{"a": 1, "a": 2}"#).jsonField("a") == 2)
    }

    @Test("A number above 2^53 keeps every digit")
    func largeNumbersKeepTheirPrecision() {
        let request = recorded(#"{"id": 9007199254740993, "huge": 123456789012345678901234567890}"#)

        #expect(request.jsonField("id") == 9_007_199_254_740_993)
        #expect(request.jsonField("id") != 9_007_199_254_740_992)
        #expect(request.jsonField("id") == .number("9007199254740993"))
        #expect(request.jsonField("huge") == .number("123456789012345678901234567890"))
        #expect(request.jsonField("huge") != .number("123456789012345678901234567891"))
    }

    @Test("Numbers compare by value, whatever their text")
    func numbersCompareByValue() {
        #expect(JSONValue.number("10") == .number("1e1"))
        #expect(JSONValue.number("10") == .number("10.0"))
        #expect(JSONValue.number("10") == .number("100E-1"))
        #expect(JSONValue.number("0.1250") == .number("1.25e-1"))
        #expect(JSONValue.number("-0") == .number("0.0e5"))
        #expect(JSONValue.number("-1.5") == -1.5)
        #expect(JSONValue.number("1") != .number("2"))
        #expect(JSONValue.number("1") != .number("-1"))
        #expect(JSONValue.number("1") != .number("10"))
    }

    @Test("A number whose text isn't JSON, or whose exponent is too big, compares by its text")
    func unreadableNumbersCompareByText() {
        #expect(JSONValue.number("ten") == .number("ten"))
        #expect(JSONValue.number("ten") != .number("10"))
        #expect(JSONValue.number("10") != .number("ten"))
        #expect(JSONValue.number("1e99999999999999999999") == .number("1e99999999999999999999"))
        #expect(JSONValue.number("1e99999999999999999999") != .number("1e99999999999999999998"))
        #expect(JSONValue.number("10e9223372036854775807") != .number("1e9223372036854775808"))
        #expect(JSONValue.number("0e99999999999999999999") == .number("0"))
    }

    @Test("Values of different kinds or contents are not equal")
    func differentValuesAreNotEqual() {
        #expect(JSONValue.string("1") != 1)
        #expect(JSONValue.bool(true) != 1)
        #expect(JSONValue.bool(true) != false)
        #expect(JSONValue.null != false)
        let single: JSONValue = [1]
        let pair: JSONValue = [1, 2]
        let fieldOne: JSONValue = ["a": 1]
        let fieldTwo: JSONValue = ["a": 2]
        let emptyArray: JSONValue = []
        let emptyObject: JSONValue = [:]

        #expect(single != pair)
        #expect(fieldOne != fieldTwo)
        #expect(emptyArray != emptyObject)
    }
}
