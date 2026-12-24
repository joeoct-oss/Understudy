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
    let users: UserStorageSpy
    let signIn: SignIn

    init() {
        users = UserStorageSpy()
        // The child's spy forwards the parent protocol's functions to `users`.
        let storage = SyncedUserStorageSpy(userStorage: users)
        signIn = SignIn(storage: storage)
    }

    @Test("A user the storage knows is welcomed back, and not saved again")
    func welcomesBackAKnownUser() async throws {
        let knownUser = User(name: "Hassan")
        users.userSpy.willReturn(knownUser)

        let greeting = try await signIn.greeting(for: "Hassan")

        #expect(greeting == "Welcome back, Hassan")
        #expect(users.saveSpy.callCount == 0)
    }

    @Test("A user the storage doesn't know is welcomed and saved")
    func savesANewUser() async throws {
        users.userSpy.willReturn(nil)

        let greeting = try await signIn.greeting(for: "Mona")

        let savedUsers = [User(name: "Mona")]
        #expect(greeting == "Welcome, Mona")
        #expect(users.saveSpy.calls == savedUsers)
    }
}
