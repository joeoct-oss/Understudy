//
//  ManifestCall.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A call in a manifest, such as `.target(name: "Domain", path: "Code/Domain")`.
struct ManifestCall {
    /// The function called, such as `target`.
    let name: String
    /// The labels of the arguments the call is inside, such as `targets` for a target a package
    /// declares.
    let enclosingLabels: Set<String>
    /// Whether the call is the value of a variable written as a `Target` or a `[Target]`, or is
    /// written `Target.target(...)`, so it can't be a dependency.
    let isTypedAsTarget: Bool
    /// The tokens of each labelled argument, by its label.
    private let arguments: [String: [ManifestToken]]

    /// The labels of its arguments.
    var labels: Set<String> {
        Set(arguments.keys)
    }

    /// The call to `name` at `index` of `tokens`, inside the arguments `enclosingLabels`.
    private init(name: String, enclosingLabels: Set<String>, at index: Int, of tokens: [ManifestToken]) {
        self.name = name
        self.enclosingLabels = enclosingLabels
        isTypedAsTarget = Self.isTypedAsTarget(tokens[..<index])
        // `var` because each argument is added as it ends.
        var arguments: [String: [ManifestToken]] = [:]
        // `var` because each token is added until the argument ends.
        var argument: [ManifestToken] = []
        // `var` because each bracket goes one deeper or comes back.
        var depth = 0
        for token in tokens[(index + 2)...] {
            if depth == 0, token == .symbol(",") || token == .symbol(")") {
                Self.add(argument, to: &arguments)
                argument = []
                if token == .symbol(")") {
                    break
                }
                continue
            }
            depth += token.depthChange
            argument.append(token)
        }
        self.arguments = arguments
    }

    /// Every call in `tokens` to a function in `names`, in order, those inside another included.
    static func calls(to names: Set<String>, in tokens: [ManifestToken]) -> [Self] {
        let labels = enclosingLabels(in: tokens)
        return tokens.indices.compactMap { index in
            guard
                case .word(let name) = tokens[index],
                names.contains(name),
                tokens.dropFirst(index + 1).first == .symbol("(")
            else {
                return nil
            }
            return Self(name: name, enclosingLabels: labels[index], at: index, of: tokens)
        }
    }

    /// Whether a call after `tokens` is written on `Target`, or is in the value of the last
    /// variable before it and that one's type is `Target` or `[Target]`.
    private static func isTypedAsTarget(_ tokens: ArraySlice<ManifestToken>) -> Bool {
        let target = ManifestToken.word("Target")
        let member = [target, .symbol(".")]
        let single = [.symbol(":"), target, .symbol("=")]
        let list = [.symbol(":"), .symbol("["), target, .symbol("]"), .symbol("=")]
        let keyword = tokens.lastIndex { token in token == .word("let") || token == .word("var") }
        let typed = keyword.map { start in tokens[start...].dropFirst(2) } ?? []
        let isInTypedValue = [single, list].contains { type in
            typed.starts(with: type) && isOneValue(typed.dropFirst(type.count))
        }
        return tokens.suffix(2).elementsEqual(member) || isInTypedValue
    }

    /// Whether `tokens`, the start of a variable's value, are all part of it: no bracket around the
    /// variable ends among them, and no other statement starts.
    private static func isOneValue(_ tokens: ArraySlice<ManifestToken>) -> Bool {
        // `var` because each bracket goes one deeper or comes back.
        var depth = 0
        // `var` because a word after a whole value starts a statement, and one after `?` doesn't.
        var followsValue = false
        // `var` because a word such as `if` names a member after a dot, and is a keyword elsewhere.
        var followsDot = false
        for token in tokens {
            depth += token.depthChange
            if depth < 0 || (depth == 0 && followsValue && token.startsStatement) {
                return false
            }
            if case .word = token, followsDot {
                followsValue = true
            } else {
                followsValue = token.endsValue
            }
            followsDot = token == .symbol(".")
        }
        return true
    }

    /// The labels of the arguments each of `tokens` is inside. A word before a `:` is a label only
    /// at the start of a call's argument: elsewhere it is a name with its type, as in
    /// `let targets: [Target]`, or a choice, as in `isFull ? extras : []`.
    private static func enclosingLabels(in tokens: [ManifestToken]) -> [Set<String>] {
        // `var` because each opening bracket adds the argument it is in, and its end takes it off.
        var brackets: [(symbol: ManifestToken, labels: Set<String>)] = []
        // `var` because each argument starts with its own label.
        var current: Set<String> = []
        return tokens.indices.map { index in
            let token = tokens[index]
            if token.depthChange > 0 {
                brackets.append((token, current))
            } else if token.depthChange < 0 {
                current = brackets.popLast()?.labels ?? []
            } else if let bracket = brackets.last, bracket.symbol == .symbol("(") {
                let startsArgument = tokens[index - 1] == .symbol("(") || tokens[index - 1] == .symbol(",")
                if token == .symbol(",") {
                    current = bracket.labels
                } else if startsArgument, case .word(let label) = token,
                    tokens.dropFirst(index + 1).first == .symbol(":")
                {
                    current.insert(label)
                }
            }
            return current
        }
    }

    /// Adds `argument`, written `label: value`, to `arguments`. One with no label is left out.
    private static func add(_ argument: [ManifestToken], to arguments: inout [String: [ManifestToken]]) {
        if case .word(let label) = argument.first, argument.dropFirst().first == .symbol(":") {
            arguments[label] = Array(argument.dropFirst(2))
        }
    }

    /// The argument `label`, read as one plain text.
    func text(_ label: String) -> ManifestArgument<String> {
        guard let tokens = arguments[label] else {
            return .absent
        }
        guard tokens.count == 1, let text = tokens.first?.text else {
            return .unreadable
        }
        return .value(text)
    }

    /// The argument `label`, read as a list of plain texts.
    func list(_ label: String) -> ManifestArgument<[String]> {
        guard let tokens = arguments[label] else {
            return .absent
        }
        let items = tokens.dropFirst().dropLast().filter { token in token != .symbol(",") }
        let texts = items.compactMap { item in item.text }
        let isList = tokens.first == .symbol("[") && tokens.last == .symbol("]")
        return isList && texts.count == items.count ? .value(texts) : .unreadable
    }
}

/// An argument read from a manifest's text.
enum ManifestArgument<Value> {
    /// The call doesn't give it.
    case absent
    /// The call gives it, but not plainly, such as with a variable.
    case unreadable
    /// What the call gives.
    case value(Value)

    /// Whether the call gives it, but not plainly.
    var isUnreadable: Bool {
        guard case .unreadable = self else {
            return false
        }
        return true
    }

    /// The value, when there is one.
    var value: Value? {
        guard case .value(let value) = self else {
            return nil
        }
        return value
    }
}

/// Two declarations of a target are the same when their arguments are.
extension ManifestArgument: Equatable where Value: Equatable { }
