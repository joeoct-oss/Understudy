//
//  ModuleSpyList.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// What `understudy-spies write` found in one module, for the check across all the modules a
/// test target tests: the protocols it marked, the parents their spies forward to, the
/// protocols `@GenerateSpies` already writes a spy for, and the marked ones whose spy the test
/// target writes by hand.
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
        /// The `#if` conditions it sits under, outermost first; empty when it is compiled
        /// everywhere.
        public let conditions: [String]

        /// The protocol `name`, written at `place` under `conditions`.
        public init(name: String, place: SourcePlace, conditions: [String] = []) {
            self.name = name
            self.place = place
            self.conditions = conditions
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
        /// The modules the child's file imports, where the parent can come from besides the
        /// child's own module.
        public let imports: [String]
        /// Whether the child's own module declares a type of the parent's name, which Swift then
        /// picks over any imported one, so only that module's spy counts.
        public let isDeclaredInModule: Bool
        /// The modules among `imports` that the child's file imports only through a scoped
        /// import, such as `import protocol Clocks.Clock`, which brings in the parent but not the
        /// spy `@GenerateSpies` writes beside it.
        public let scopedImports: [String]

        /// The parent `name` that `child` inherits, written at `place` in a file that imports
        /// `imports`, `scopedImports` of them only through a scoped import, declared in the
        /// child's own module or not.
        public init(
            name: String,
            child: String,
            place: SourcePlace,
            imports: [String] = [],
            scopedImports: [String] = [],
            isDeclaredInModule: Bool = false
        ) {
            self.name = name
            self.child = child
            self.place = place
            self.imports = imports
            self.scopedImports = scopedImports
            self.isDeclaredInModule = isDeclaredInModule
        }
    }

    /// The module's name.
    public let module: String
    /// Its marked protocols whose spy is written, somewhere, or that can't have one.
    public let marked: [Marked]
    /// The parents those protocols' spies forward to.
    public let parents: [Parent]
    /// Its protocols that carry `@GenerateSpies`, whose spies the macro writes in the module
    /// itself.
    public let macroSpied: [String]
    /// Its marked protocols whose spy the test target declares by hand wherever the protocol is
    /// compiled, so none is written and a written spy can't forward to it. One the test target
    /// declares only under some `#if` is still written elsewhere, and isn't listed here.
    public let replaced: [Marked]

    /// The list of `module`.
    public init(
        module: String,
        marked: [Marked],
        parents: [Parent],
        macroSpied: [String],
        replaced: [Marked] = []
    ) {
        self.module = module
        self.marked = marked
        self.parents = parents
        self.macroSpied = macroSpied
        self.replaced = replaced
    }
}
