//
//  GeneratedComment.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The comments in the generated code that hold names from the user's code, so their length isn't
/// known here: they wrap by themselves, like the comments written by hand.
enum GeneratedComment {
    /// How long a line can be, its marker included. The code can be 16 columns in, as the body of
    /// a member of a type nested two deep is, and the comment still ends by column 100.
    private static let width = 84

    /// `text` as the lines of a doc comment, each with its line break.
    static func documentation(_ text: String) -> String {
        lines(text, marker: "///").map { line in line + "\n" }.joined()
    }

    /// `text` as the lines of a comment in a body, each with its line break.
    static func inBody(_ text: String) -> String {
        lines(text, marker: "//").map { line in line + "\n" }.joined()
    }

    /// `text` as comment lines that each start with `marker`. A word longer than a line gets one of
    /// its own.
    static func lines(_ text: String, marker: String) -> [String] {
        text.split(separator: " ").reduce(into: []) { lines, word in
            if let last = lines.last, last.count + 1 + word.count <= width {
                lines[lines.count - 1] = "\(last) \(word)"
            } else {
                lines.append("\(marker) \(word)")
            }
        }
    }
}
