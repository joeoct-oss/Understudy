//
//  ProtocolSpy+WorkingFake.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// Which of a protocol's requirements its spy can pass on to a working fake, and how it keeps one.
extension ProtocolSpy {
    /// The name of the spy's stored property that holds the fake, with as many underscores after it
    /// as it takes for no requirement and no parent's spy to have that name in the initializer.
    var storedFake: String {
        let names = requirements.map(\.baseName) + parents.map(\.label)
        let taken = Set(names.map(FunctionRequirement.unescaped))
        // `var` because each underscore is added as a name is found taken.
        var name = GeneratedName.storedFake
        while taken.contains(name) {
            name += "_"
        }
        return name
    }

    /// The protocol the fake conforms to, with the associated types that `any` of it names, such as
    /// `Repository<Item>`.
    var fakeProtocol: String {
        let primary = declaration.primaryAssociatedTypeClause?.primaryAssociatedTypes.map(\.name.text) ?? []
        return name + (primary.isEmpty ? "" : "<" + primary.joined(separator: ", ") + ">")
    }

    /// How the spy keeps the working fake it stands in front of; `nil` when it can't have one.
    var fakeStorage: FakeStorage? {
        guard !forwardedSpies.isEmpty else {
            return nil
        }
        let sets = zip(requirements, spyNames).contains { requirement, name in
            guard forwardedSpies.contains(name) else {
                return false
            }
            return requirement.setSpyType != nil || (requirement as? PropertyRequirement)?.isSettable == true
        }
        let instances = zip(requirements, spyNames).filter { requirement, _ in !requirement.isStatic }
        return FakeStorage(
            name: storedFake,
            protocolType: fakeProtocol,
            isObject: sets && !isActor,
            forwarded: instances.filter { _, name in forwardedSpies.contains(name) },
            keptSpies: instances.map(\.1).filter { name in !forwardedSpies.contains(name) },
            isPrivate: false,
            isActor: isActor
        )
    }

    /// The names of the spies whose unscripted calls can go to a working fake. None for a protocol
    /// with an `init`, whose doubles the code under test builds, for one with an associated type
    /// that `any` of the protocol can't name, and for one that declares the `unownedExecutor` the
    /// spy of an actor protocol may write.
    static func forwardedSpies(
        of declaration: ProtocolDeclSyntax,
        among requirements: Zip2Sequence<[any Requirement], [String]>,
        generics: SpyGenerics
    ) -> Set<String> {
        let primary = Set(declaration.primaryAssociatedTypeClause?.primaryAssociatedTypes.map(\.name.text) ?? [])
        let hasInit = requirements.contains { requirement, _ in requirement is InitializerRequirement }
        let isActor = declaration.inherits("Actor", of: "_Concurrency")
        let namesExecutor =
            isActor
            && requirements.contains { requirement, _ in
                FunctionRequirement.unescaped(requirement.baseName) == "unownedExecutor"
            }
        guard !hasInit, !namesExecutor,
            primary.isSuperset(of: generics.parameters.map(\.name))
        else {
            return []
        }
        let known = generics.parameters.map(\.name) + generics.aliases.map(\.name)
        let isIdentifiable = declaration.inherits("Identifiable")
        // `any` of an `Identifiable` protocol doesn't know its `ID` unless the protocol settles it.
        let hidesIdentity = isIdentifiable && !known.contains("ID")
        let isolation: DoubleIsolation =
            isActor ? .ownActor : declaration.attributes.mayHoldGlobalActor ? .globalActor : .none
        let forwarded = requirements.filter { requirement, _ in
            let namesIdentity = requirement.nameToken.enclosingMember?.unqualifiedNames.contains("ID") == true
            // `Identifiable` reads the `id` off the actor its fake lives on, unless the protocol
            // lets anyone read it.
            let isOnActor = (requirement as? PropertyRequirement)?.isNonisolated != true
            let isNonisolatedIdentity =
                isIdentifiable && requirement.baseName == "id"
                && (isolation == .globalActor || isolation == .ownActor && isOnActor)
            let isForwardable = (requirement as? any SpiedMember)?.isForwardable(from: isolation) == true
            return isForwardable
                && !(hidesIdentity && namesIdentity) && !isNonisolatedIdentity
        }
        return Set(forwarded.map(\.1))
    }
}

extension TokenSyntax {
    /// The member of a protocol the token is in, such as the whole `func` for its name.
    fileprivate var enclosingMember: Syntax? {
        sequence(first: Syntax(self), next: \.parent)
            .first { node in node.parent?.is(MemberBlockItemSyntax.self) == true }
    }
}
