//
//  JSONReader.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Reads a body as JSON (RFC 8259) into a ``RecordedRequest/JSONValue``, keeping each number's
/// text. `JSONSerialization` and `JSONDecoder` read numbers as `Double` or a fixed-size integer,
/// which loses the digits of an id above 2^53, so the body is read here byte by byte instead.
///
/// Each read starts at a position in the bytes and gives what it read with the position after it,
/// or `nil` when the bytes there aren't what JSON allows.
struct JSONReader {
    /// What one read found, and the position of the first byte after it.
    struct Read<Value> {
        /// What was read.
        let value: Value

        /// The position of the first byte after what was read.
        let end: Int
    }

    /// How deep arrays and objects may nest before the body is refused, so a hostile body can't
    /// exhaust the stack: the same limit Foundation's own reader keeps.
    static let maximumDepth = 512

    /// The bytes JSON allows between values: space, tab, line feed and carriage return.
    static let whitespace: Set<UInt8> = [0x20, 0x09, 0x0A, 0x0D]

    /// What the character after a backslash stands for, except `u`, which four hex digits follow.
    static let escapes: [UInt8: [UInt8]] = [
        UInt8(ascii: "\""): Array("\"".utf8), UInt8(ascii: "\\"): Array("\\".utf8), UInt8(ascii: "/"): Array("/".utf8),
        UInt8(ascii: "b"): Array("\u{8}".utf8), UInt8(ascii: "f"): Array("\u{C}".utf8),
        UInt8(ascii: "n"): Array("\n".utf8),
        UInt8(ascii: "r"): Array("\r".utf8), UInt8(ascii: "t"): Array("\t".utf8),
    ]

    /// The bytes being read.
    let bytes: [UInt8]

    /// A reader of `bytes`.
    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// `body` read as one JSON value with only whitespace around it, or `nil` when it isn't JSON.
    static func value(of body: Data) -> RecordedRequest.JSONValue? {
        let reader = JSONReader(Array(body))
        let read = reader.readValue(at: 0)
        return read.flatMap { found in reader.skipWhitespace(from: found.end) == reader.bytes.count ? found.value : nil
        }
    }

    /// Whether `text` is one whole JSON number, such as `-1.5e3`.
    static func isNumber(_ text: String) -> Bool {
        let reader = JSONReader(Array(text.utf8))
        return reader.readNumber(at: 0)?.end == reader.bytes.count
    }

    /// `bytes` decoded as UTF-8, or `nil` when they aren't UTF-8. Decoded by hand, since
    /// Foundation's `String(bytes:encoding:)` drops a byte order mark at the start, which inside a
    /// JSON string is part of the text.
    static func decodedUTF8(_ bytes: [UInt8]) -> String? {
        // `var` because decoding reads from it.
        var iterator = bytes.makeIterator()
        // `var` because decoding uses it as its buffer.
        var decoder = UTF8()
        // `var` because each character decoded adds to it.
        var scalars = String.UnicodeScalarView()
        // `var` because each step gives the next result.
        var result = decoder.decode(&iterator)
        while case .scalarValue(let scalar) = result {
            scalars.append(scalar)
            result = decoder.decode(&iterator)
        }
        guard case .emptyInput = result else {
            return nil
        }
        return String(scalars)
    }

    /// The value at `start`, after any whitespace. Arrays and objects are read in a loop that
    /// keeps the ones still open in a list, not by calling itself, so a deep body can't exhaust
    /// the stack of the thread that reads it, however small that stack is.
    func readValue(at start: Int) -> Read<RecordedRequest.JSONValue>? {
        // `var` because a container is added when it opens and taken off when it closes.
        var open: [OpenContainer] = []
        // `var` because each step reads on from where the last one ended.
        var position = start
        while let opening = readOpening(at: position, depth: open.count) {
            if case .container(let container) = opening.value {
                open.append(container)
                position = opening.end
                continue
            }
            guard case .value(let value) = opening.value,
                let next = close(Read(value: value, end: opening.end), in: &open)
            else {
                return nil
            }
            if let whole = next.value {
                return Read(value: whole, end: next.end)
            }
            position = next.end
        }
        return nil
    }

    /// What starts at `start`, after any whitespace: a whole value, such as a string or an empty
    /// array, or an array or object whose contents follow, inside `depth` open ones.
    func readOpening(at start: Int, depth: Int) -> Read<Opening>? {
        let position = skipWhitespace(from: start)
        switch byte(at: position) {
        case UInt8(ascii: "{"):
            return readObjectStart(at: position, depth: depth)
        case UInt8(ascii: "["):
            return readArrayStart(at: position, depth: depth)
        default:
            return readScalar(at: position).map { read in Read(value: .value(read.value), end: read.end) }
        }
    }

    /// The string, `true`, `false`, `null` or number at `start`.
    func readScalar(at start: Int) -> Read<RecordedRequest.JSONValue>? {
        switch byte(at: start) {
        case UInt8(ascii: "\""):
            return readString(at: start).map { read in Read(value: .string(read.value), end: read.end) }
        case UInt8(ascii: "t"):
            return readWord("true", at: start, as: .bool(true))
        case UInt8(ascii: "f"):
            return readWord("false", at: start, as: .bool(false))
        case UInt8(ascii: "n"):
            return readWord("null", at: start, as: .null)
        default:
            return readNumber(at: start).map { read in Read(value: .number(read.value), end: read.end) }
        }
    }

    /// The object whose `{` is at `start`: whole when it's empty, else open with its first key
    /// read; refused when it would nest deeper than ``maximumDepth``.
    func readObjectStart(at start: Int, depth: Int) -> Read<Opening>? {
        guard depth < Self.maximumDepth else {
            return nil
        }
        let first = skipWhitespace(from: start + 1)
        let noFields: [String: RecordedRequest.JSONValue] = [:]
        guard byte(at: first) != UInt8(ascii: "}") else {
            return Read(value: .value(.object(noFields)), end: first + 1)
        }
        let container = OpenContainer(closer: UInt8(ascii: "}"))
        return readKey(at: first, into: container).map { end in Read(value: .container(container), end: end) }
    }

    /// The array whose `[` is at `start`: whole when it's empty, else open; refused when it would
    /// nest deeper than ``maximumDepth``.
    func readArrayStart(at start: Int, depth: Int) -> Read<Opening>? {
        guard depth < Self.maximumDepth else {
            return nil
        }
        let first = skipWhitespace(from: start + 1)
        let noElements: [RecordedRequest.JSONValue] = []
        return byte(at: first) == UInt8(ascii: "]")
            ? Read(value: .value(.array(noElements)), end: first + 1)
            : Read(value: .container(OpenContainer(closer: UInt8(ascii: "]"))), end: first)
    }

    /// Reads an object's `"key":` at `start` or the whitespace before it into `container`, and
    /// gives the position after the colon.
    func readKey(at start: Int, into container: OpenContainer) -> Int? {
        let keyStart = skipWhitespace(from: start)
        let key = byte(at: keyStart) == UInt8(ascii: "\"") ? readString(at: keyStart) : nil
        let colon = key.map { read in skipWhitespace(from: read.end) }
        let hasColon = colon.map { position in byte(at: position) == UInt8(ascii: ":") } ?? false
        guard let key, let colon, hasColon else {
            return nil
        }
        container.key = key.value
        return colon + 1
    }

    /// Adds `finished` to the innermost open container, and closes each container it ends: gives
    /// the whole value once none is left open, or no value and the position where the next one
    /// starts after a comma.
    func close(
        _ finished: Read<RecordedRequest.JSONValue>,
        in open: inout [OpenContainer]
    ) -> Read<RecordedRequest.JSONValue?>? {
        // `var` because each container the value closes becomes the value its parent holds.
        var value = finished
        while let parent = open.last {
            parent.add(value.value)
            let position = skipWhitespace(from: value.end)
            if byte(at: position) == UInt8(ascii: ",") {
                return readNext(in: parent, after: position + 1)
            }
            guard byte(at: position) == parent.closer else {
                return nil
            }
            open.removeLast()
            value = Read(value: parent.value, end: position + 1)
        }
        return Read(value: value.value, end: value.end)
    }

    /// Where the next value of `parent` starts after the comma before `start`: there for an
    /// array, after the next key's colon for an object.
    func readNext(in parent: OpenContainer, after start: Int) -> Read<RecordedRequest.JSONValue?>? {
        guard parent.closer == UInt8(ascii: "}") else {
            return Read(value: nil, end: start)
        }
        return readKey(at: start, into: parent).map { end in Read(value: nil, end: end) }
    }

    /// The string whose opening quote is at `start`, with its escapes undone; `nil` when it doesn't
    /// end, holds a control character or a bad escape, or isn't UTF-8.
    func readString(at start: Int) -> Read<String>? {
        // `var` because each character read moves it on.
        var position = start + 1
        // `var` because each character read adds its bytes.
        var text: [UInt8] = []
        while byte(at: position) != UInt8(ascii: "\"") {
            guard let character = readCharacter(at: position) else {
                return nil
            }
            text += character.value
            position = character.end
        }
        return Self.decodedUTF8(text).map { value in Read(value: value, end: position + 1) }
    }

    /// The UTF-8 bytes of the one character of a string at `start`: a byte as it is, or what an
    /// escape stands for; `nil` at the end of the body or at a control character.
    func readCharacter(at start: Int) -> Read<[UInt8]>? {
        let first = byte(at: start)
        guard let first, first >= 0x20 else {
            return nil
        }
        return first == UInt8(ascii: "\\")
            ? readEscape(at: start + 1) : Read(value: Array(bytes[start...start]), end: start + 1)
    }

    /// The UTF-8 bytes of what the escape whose letter is at `start` stands for.
    func readEscape(at start: Int) -> Read<[UInt8]>? {
        let letter = byte(at: start)
        let simple = letter.flatMap { escaped in Self.escapes[escaped] }
        let scalar = letter == UInt8(ascii: "u") ? readUnicodeEscape(at: start + 1) : nil
        let unicode = scalar.map { read in Read(value: Array(String(read.value).utf8), end: read.end) }
        return simple.map { value in Read(value: value, end: start + 1) } ?? unicode
    }

    /// The character of the four hex digits at `start`, with a second `\uXXXX` when the first is
    /// the lead half of a surrogate pair; `nil` for a lone half.
    func readUnicodeEscape(at start: Int) -> Read<Unicode.Scalar>? {
        guard let lead = readHexUnit(at: start) else {
            return nil
        }
        guard UTF16.isLeadSurrogate(lead.value) else {
            return Unicode.Scalar(lead.value).map { scalar in Read(value: scalar, end: lead.end) }
        }
        let hasSecondEscape = bytes[lead.end...].starts(with: #"\u"#.utf8)
        let trail = hasSecondEscape ? readHexUnit(at: lead.end + 2) : nil
        guard let trail, UTF16.isTrailSurrogate(trail.value) else {
            return nil
        }
        let combined = 0x10000 + ((UInt32(lead.value) - 0xD800) << 10) + (UInt32(trail.value) - 0xDC00)
        return Unicode.Scalar(combined).map { scalar in Read(value: scalar, end: trail.end) }
    }

    /// The four hex digits at `start` as one UTF-16 code unit.
    func readHexUnit(at start: Int) -> Read<UInt16>? {
        let digits = bytes[start...].prefix(4)
        let text = digits.count == 4 ? String(bytes: digits, encoding: .ascii) : nil
        let isHex = text?.allSatisfy(\.isHexDigit) ?? false
        let unit = isHex ? text.flatMap { hex in UInt16(hex, radix: 16) } : nil
        return unit.map { value in Read(value: value, end: start + 4) }
    }

    /// The number's text at `start`, such as `-12.5e3`, checked against JSON's grammar: no leading
    /// `+`, zeros or `.`, and digits after a `.` or an exponent's `e`.
    func readNumber(at start: Int) -> Read<String>? {
        let afterSign = start + (byte(at: start) == UInt8(ascii: "-") ? 1 : 0)
        let wholeEnd = byte(at: afterSign) == UInt8(ascii: "0") ? afterSign + 1 : skipDigits(from: afterSign)
        let hasPoint = byte(at: wholeEnd) == UInt8(ascii: ".")
        let fractionEnd = hasPoint ? skipDigits(from: wholeEnd + 1) : wholeEnd
        let hasExponent = byte(at: fractionEnd).map { letter in (letter | 0x20) == UInt8(ascii: "e") } ?? false
        let signEnd = fractionEnd + (hasExponent ? 1 : 0)
        let hasExponentSign =
            hasExponent && (byte(at: signEnd) == UInt8(ascii: "+") || byte(at: signEnd) == UInt8(ascii: "-"))
        let exponentStart = signEnd + (hasExponentSign ? 1 : 0)
        let exponentEnd = hasExponent ? skipDigits(from: exponentStart) : fractionEnd
        let isNumber =
            wholeEnd > afterSign && (!hasPoint || fractionEnd > wholeEnd + 1)
            && (!hasExponent || exponentEnd > exponentStart)
        let text = isNumber ? String(bytes: bytes[start..<exponentEnd], encoding: .ascii) : nil
        return text.map { value in Read(value: value, end: exponentEnd) }
    }

    /// `value` when the bytes at `start` spell `word`.
    func readWord(
        _ word: String,
        at start: Int,
        as value: RecordedRequest.JSONValue
    ) -> Read<RecordedRequest.JSONValue>? {
        bytes[start...].starts(with: word.utf8) ? Read(value: value, end: start + word.utf8.count) : nil
    }

    /// The position of the first byte at or after `start` that isn't whitespace.
    func skipWhitespace(from start: Int) -> Int {
        bytes[start...].firstIndex { byte in !Self.whitespace.contains(byte) } ?? bytes.count
    }

    /// The position of the first byte at or after `start` that isn't a decimal digit.
    func skipDigits(from start: Int) -> Int {
        bytes[start...].firstIndex { byte in !(UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) } ?? bytes.count
    }

    /// The byte at `position`, or `nil` past the end.
    func byte(at position: Int) -> UInt8? {
        position < bytes.count ? bytes[position] : nil
    }
}
