//
//  ModuleSpyList.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// What `understudy-spies write` found in one module, for the check across all the modules a
/// test target tests: the protocols it marked, the parents their spies forward to, and the
/// protocols `@GenerateSpies` already writes a spy for.
///
/// - `Codable`: `write` saves it as a file that `check` reads.
/// - `Equatable`, `Sendable`: tests compare it, and a result can cross to any task.
public struct ModuleSpyList: Codable, Equatable, Sendable {
    /// A protocol marked `// understudy:spy`.
    ///
    /// - `Codable`, `Equatable`, `Sendable`: part of the list.
    public struct Marked: Codable, Equatable, Sendable {
        /// The protocol's name.
        public let name: String
        /// Where the protocol's name is written.
        public let place: SourcePlace

        /// The protocol `name`, written at `place`.
        public init(name: String, place: SourcePlace) {
            self.name = name
            self.place = place
        }
    }

    /// A parent a marked protocol inherits, whose spy its own spy forwards to.
    ///
    /// - `Codable`, `Equatable`, `Sendable`: part of the list.
    public struct Parent: Codable, Equatable, Sendable {
        /// The parent as the child writes it, such as `UserStorage`.
        public let name: String
        /// The marked protocol that inherits it.
        public let child: String
        /// Where the child writes the parent.
        public let place: SourcePlace

        /// The parent `name` that `child` inherits, written at `place`.
        public init(name: String, child: String, place: SourcePlace) {
            self.name = name
            self.child = child
            self.place = place
        }
    }

    /// The module's name.
    public let module: String
    /// Its marked protocols.
    public let marked: [Marked]
    /// The parents those protocols' spies forward to.
    public let parents: [Parent]
    /// Its protocols that carry `@GenerateSpies`, whose spies the macro writes in the module
    /// itself.
    public let macroSpied: [String]

    /// The list of `module`.
    public init(module: String, marked: [Marked], parents: [Parent], macroSpied: [String]) {
        self.module = module
        self.marked = marked
        self.parents = parents
        self.macroSpied = macroSpied
    }
}
