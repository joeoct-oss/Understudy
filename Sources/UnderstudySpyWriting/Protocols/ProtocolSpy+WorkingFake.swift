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
    /// The name of the spy's stored property that holds the fake.
    var storedFake: String {
        unusedName(GeneratedName.storedFake)
    }

    /// The name of the spy's static property that holds the working type.
    private var storedFakeType: String {
        unusedName(GeneratedName.storedFakeType)
    }

    /// How the spy keeps the working type its static members stand in front of; `nil` when it can't
    /// have one.
    var fakeTypeStorage: FakeTypeStorage? {
        guard !forwardedStatics.isEmpty else {
            return nil
        }
        let statics = zip(requirements, spyNames).filter { requirement, _ in requirement.isStatic }.map(\.1)
        return FakeTypeStorage(
            name: storedFakeType,
            protocolType: name,
            staysOnActor: DoubleIsolation(isActor: isActor, attributes: declaration.attributes) == .globalActor,
            forwardedSpies: statics.filter { name in forwardedStatics.contains(name) },
            keptSpies: statics.filter { name in !forwardedStatics.contains(name) },
            isPrivate: false
        )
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
        parents: [Parent],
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
        let isIdentifiable = declaration.inherits("Identifiable")
        let hidesIdentity = hidesIdentity(declaration, parents: parents, generics: generics)
        let isolation = DoubleIsolation(isActor: isActor, attributes: declaration.attributes)
        let forwarded = requirements.filter { requirement, _ in
            // `Identifiable` reads the `id` off the actor its fake lives on, unless the protocol
            // lets anyone read it.
            let isOnActor = (requirement as? PropertyRequirement)?.isNonisolated != true
            let isNonisolatedIdentity =
                isIdentifiable && requirement.baseName == "id"
                && (isolation == .globalActor || isolation == .ownActor && isOnActor)
            let isForwardable = (requirement as? any SpiedMember)?.isForwardable(from: isolation) == true
            return !requirement.isStatic && isForwardable
                && !(hidesIdentity && requirement.namesIdentity) && !isNonisolatedIdentity
        }
        return Set(forwarded.map(\.1))
    }

    /// The names of the static spies whose unscripted calls can go to a working type. A protocol
    /// whose spy can't have an `init(forwardingTo:)` may still have some: its static members need
    /// no instance, and one with a static requirement has no associated type that isn't fixed.
    static func forwardedStatics(
        of declaration: ProtocolDeclSyntax,
        among requirements: Zip2Sequence<[any Requirement], [String]>,
        parents: [Parent],
        generics: SpyGenerics
    ) -> Set<String> {
        let isActor = declaration.inherits("Actor", of: "_Concurrency")
        let isolation = DoubleIsolation(isActor: isActor, attributes: declaration.attributes).ofStatics
        let hidesIdentity = hidesIdentity(declaration, parents: parents, generics: generics)
        let forwarded = requirements.filter { requirement, _ in
            requirement.isStatic && (requirement as? any SpiedMember)?.isForwardable(from: isolation) == true
                && !(hidesIdentity && requirement.namesIdentity)
        }
        return Set(forwarded.map(\.1))
    }

    /// Whether `any` of the protocol may not know its `ID`: it is `Identifiable`, or has a parent
    /// that may be, which the macro can't see, and doesn't settle which type that is.
    private static func hidesIdentity(
        _ declaration: ProtocolDeclSyntax,
        parents: [Parent],
        generics: SpyGenerics
    ) -> Bool {
        let known = generics.parameters.map(\.name) + generics.aliases.map(\.name)
        return (declaration.inherits("Identifiable") || !parents.isEmpty) && !known.contains("ID")
    }
}

extension ProtocolSpy {
    /// `generated`, with as many underscores after it as it takes for no requirement and no
    /// parent's spy to have that name in the initializer.
    private func unusedName(_ generated: String) -> String {
        let names = requirements.map(\.baseName) + parents.map(\.label)
        let taken = Set(names.map(FunctionRequirement.unescaped))
        // `var` because each underscore is added as a name is found taken.
        var name = generated
        while taken.contains(name) {
            name += "_"
        }
        return name
    }

    /// How the body of the requirement `spy` stands for reaches the fake that `holder` may have;
    /// `nil` when the fake never gets it.
    func reach(for spy: String, holder: String) -> FakeReach? {
        guard forwardedSpies.contains(spy) else {
            return nil
        }
        return FakeReach(holder: "\(holder).\(storedFake)", actorProtocol: isActor ? fakeProtocol : nil)
    }

    /// How the body of the static requirement `spy` stands for reaches the working type; `nil` when
    /// the type never gets it. A child's spy, whose `holder` isn't `self`, reads the type through
    /// this protocol's spy. A static member is on no actor instance, so nothing goes around a call.
    func typeReach(for spy: String, holder: String) -> FakeReach? {
        guard forwardedStatics.contains(spy) else {
            return nil
        }
        let type = holder == "self" ? holder : own.spyType
        return FakeReach(holder: "\(type).\(storedFakeType)", actorProtocol: nil)
    }
}

extension Requirement {
    /// Whether it names the `ID` of `Identifiable`, not a generic parameter of its own.
    fileprivate var namesIdentity: Bool {
        let member = nameToken.enclosingMember
        let own = member?.as(FunctionDeclSyntax.self)?.genericParameterClause?.parameters.map(\.name.text) ?? []
        return member?.unqualifiedNames.contains("ID") == true && !own.contains("ID")
    }
}

extension TokenSyntax {
    /// The member of a protocol the token is in, such as the whole `func` for its name.
    fileprivate var enclosingMember: Syntax? {
        sequence(first: Syntax(self), next: \.parent)
            .first { node in node.parent?.is(MemberBlockItemSyntax.self) == true }
    }
}
