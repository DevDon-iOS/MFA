//
//  AccountView.swift
//  MFA
//
//  Created by 이돈혁 on 12/15/26.
//

import AuthenticationServices
import CryptoKit
import SwiftUI

struct AppleLoginRequest {
    let nonce: String

    init() {
        var random = SystemRandomNumberGenerator()
        nonce = Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &random) }).base64EncodedString()
    }

    var digest: String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func token(from data: Data?) throws -> String {
        guard let data, let token = String(data: data, encoding: .utf8), !token.isEmpty else {
            throw ServerError.invalidLogin
        }
        return token
    }
}

struct AccountView: View {
    @Environment(FirebaseCommunity.self) private var server
    @Environment(\.colorScheme) private var colorScheme
    @State private var pending: AppleLoginRequest?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 32) {
            VStack(spacing: 6) {
                Text("MFA").font(.largeTitle.bold())
                Text("Made For Alumni").foregroundStyle(.secondary)
            }
            SignInWithAppleButton(.continue) { request in
                let login = AppleLoginRequest()
                pending = login
                request.nonce = login.digest
            } onCompletion: { result in
                defer { pending = nil }
                switch result {
                case .failure(let failure):
                    if (failure as? ASAuthorizationError)?.code != .canceled {
                        error = ServerError.invalidLogin.localizedDescription
                    }
                case .success(let authorization):
                    guard let pending, let apple = authorization.credential as? ASAuthorizationAppleIDCredential else {
                        error = ServerError.invalidLogin.localizedDescription
                        return
                    }
                    let data = apple.identityToken
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            try await server.login(idToken: pending.token(from: data), nonce: pending.nonce)
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(maxWidth: 360, minHeight: 52, maxHeight: 52)
            .accessibilityIdentifier("appleLogin")
            .disabled(busy)
        }
        .overlay(alignment: .bottom) {
            if busy { ProgressView().offset(y: 36) }
        }
        .padding(24)
        .communityError($error)
    }
}

#Preview {
    AccountView()
}
