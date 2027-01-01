//
//  PackageManifest.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The products and targets a `Package.swift` declares, read from its text: a build plugin can't
/// run another package's manifest. A name, list or path written any way but plainly, such as with a
/// variable, reads as unreadable, never as a guess. So does one declared twice in two ways, such as
/// under an `#if` and its `#else`, since the text doesn't say which one the build takes.
struct PackageManifest {
    /// A target a manifest declares.
    struct Target {
        /// The calls that declare a target.
        static let kinds: Set<String> = [
            "target", "executableTarget", "testTarget", "macro", "plugin", "binaryTarget", "systemLibrary",
        ]

        /// The calls that declare a target whose module other targets import.
        static let plainKinds: Set<String> = ["target", "executableTarget"]
        /// The arguments that move a target's files from the folder its name gives.
        static let fileLabels: Set<String> = ["path", "sources", "exclude"]

        /// The arguments a dependency on a target can have.
        private static let dependencyLabels: Set<String> = ["name", "condition"]

        /// The target's name.
        let name: String
        /// The folder the target gives its files, when it gives one.
        let path: ManifestArgument<String>
        /// The files and folders in the target's folder it takes, when it doesn't take them all.
        let sources: ManifestArgument<[String]>
        /// The files and folders in the target's folder it leaves out.
        let excluded: ManifestArgument<[String]>
        /// Whether the target is a plain one, whose module other targets import.
        let isPlain: Bool
        /// Whether the call can only be the target's declaration. A `.target(name: "Domain")`
        /// outside the package's `targets:` that says no more can also be a dependency on it, kept
        /// in a variable whose type isn't written as `Target`.
        let isDeclaration: Bool

        /// The target `call` declares or may declare, or none when its name can't be read.
        init?(call: ManifestCall) {
            guard let name = call.text("name").value else {
                return nil
            }
            self.name = name
            path = call.text("path")
            sources = call.list("sources")
            excluded = call.list("exclude")
            isDeclaration =
                call.name != "target" || call.enclosingLabels.contains("targets") || call.isTypedAsTarget
                || !call.labels.isSubset(of: Self.dependencyLabels)
            isPlain = Self.plainKinds.contains(call.name)
        }

        /// Whether `call` can't declare a target: it is in another target's `dependencies:`, or it
        /// says which plugin a target uses. Only a plugin's declaration gives a `capability`.
        static func isUse(_ call: ManifestCall) -> Bool {
            call.enclosingLabels.contains("dependencies")
                || (call.name == "plugin" && !call.labels.contains("capability"))
        }

        /// Whether `other`, a declaration of the same name, takes the same files, or neither has
        /// any Swift files to take.
        func agrees(with other: Self) -> Bool {
            guard isPlain, other.isPlain else {
                return isPlain == other.isPlain
            }
            return path == other.path && sources == other.sources && excluded == other.excluded
        }
    }

    /// The targets it declares, those with no Swift module, such as a binary target, included.
    let targets: [Target]
    /// The library products it declares.
    private let libraries: [ManifestCall]
    /// Whether a target that says where its files are hides its name, so it may be any target.
    private let hidesATargetName: Bool
    /// Every text it holds.
    private let texts: Set<String>

    /// What the manifest `text` declares.
    init(text: String) {
        let tokens = ManifestTokens(text: text).tokens
        texts = Set(tokens.compactMap { token in token.text })
        let libraryCalls: Set<String> = ["library"]
        libraries = ManifestCall.calls(to: libraryCalls, in: tokens)
        let calls = ManifestCall.calls(to: Target.kinds, in: tokens).filter { call in !Target.isUse(call) }
        targets = calls.compactMap(Target.init(call:))
        hidesATargetName = calls.contains { call in
            Target.plainKinds.contains(call.name) && call.text("name").isUnreadable
                && !call.labels.isDisjoint(with: Target.fileLabels)
        }
    }

    /// Whether it declares the library `product`.
    func declares(product: String) -> Bool {
        !libraries(named: product).isEmpty
    }

    /// The names of the targets the library `product` holds, or none when it doesn't show them, or
    /// is declared again with others.
    func targets(ofProduct product: String) -> [String]? {
        let lists = libraries(named: product).map { library in library.list("targets") }
        guard let first = lists.first, lists.allSatisfy({ list in list == first }) else {
            return nil
        }
        return first.value
    }

    /// The target `name`, or none when the manifest doesn't show it, or declares it again with
    /// other files. A call that may be only a dependency on it is no answer while another target
    /// hides its name, since that one can be the declaration.
    func target(named name: String) -> Target? {
        let declarations = declarations(ofTarget: name)
        guard let first = declarations.first else {
            return hidesATargetName ? nil : targets.first { target in target.name == name }
        }
        return declarations.allSatisfy(first.agrees(with:)) ? first : nil
    }

    /// Whether the target `name` has no Swift sources to read: every declaration of it is a binary
    /// or system library target, a macro or a plugin.
    func namesNoSources(target name: String) -> Bool {
        let declarations = declarations(ofTarget: name)
        return !declarations.isEmpty && !declarations.contains(where: \.isPlain)
    }

    /// Whether the manifest names `text` anywhere, such as a product another package brings.
    func names(_ text: String) -> Bool {
        texts.contains(text)
    }

    /// Every call that can only declare the target `name`.
    private func declarations(ofTarget name: String) -> [Target] {
        targets.filter { target in target.name == name && target.isDeclaration }
    }

    /// Every declaration of the library `product`.
    private func libraries(named product: String) -> [ManifestCall] {
        libraries.filter { library in library.text("name").value == product }
    }
}
