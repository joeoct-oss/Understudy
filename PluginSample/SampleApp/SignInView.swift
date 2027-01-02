//
//  SignInView.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Account
import SwiftUI

/// Asks for a name and shows the greeting for it.
struct SignInView: View {
    let signIn: SignIn
    let linkOpener: any LinkOpener

    @State private var name = ""
    @State private var greeting = ""

    var body: some View {
        Form {
            TextField("Name", text: $name)
            Button("Sign in") {
                Task { await showGreeting() }
            }
            .disabled(name.isEmpty)
            Text(greeting)
            Button("Help") {
                Task { await openHelp() }
            }
        }
        .padding()
    }

    private func showGreeting() async {
        do {
            greeting = try await signIn.greeting(for: name)
        } catch {
            greeting = "Couldn't sign in: \(error.localizedDescription)"
        }
    }

    private func openHelp() async {
        guard let help = URL(string: "https://github.com/joeoct-oss/Understudy") else {
            return
        }
        if await !linkOpener.open(help) {
            greeting = "Couldn't open the help page."
        }
    }
}
