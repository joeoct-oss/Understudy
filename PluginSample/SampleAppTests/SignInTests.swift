//
//  SignInTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Account
import Domain
import Testing
import Understudy

// No file declares the spies used here: GenerateSpiesPlugin writes them into this target as it
// builds. UserStorageSpy comes from the Domain package, SyncedUserStorageSpy from the Account
// framework.

@Suite struct SignInTests {
    let users = UserStorageSpy()

    @Test("A user the storage knows is welcomed back, and not saved again")
    func welcomesBackAKnownUser() async throws {
        users.userSpy.willReturn(User(name: "Hassan"))

        let greeting = try await SignIn(storage: syncedStorage()).greeting(for: "Hassan")

        #expect(greeting == "Welcome back, Hassan")
        #expect(users.saveSpy.callCount == 0)
    }

    @Test("A user the storage doesn't know is saved")
    func savesANewUser() async throws {
        users.userSpy.willReturn(nil)

        let greeting = try await SignIn(storage: syncedStorage()).greeting(for: "Mona")

        #expect(greeting == "Welcome, Mona")
        let savedUsers = [User(name: "Mona")]
        #expect(users.saveSpy.calls == savedUsers)
    }

    /// A storage that shares `users`: its spy forwards the parent protocol's functions there.
    private func syncedStorage() -> SyncedUserStorageSpy {
        SyncedUserStorageSpy(userStorage: users)
    }
}
