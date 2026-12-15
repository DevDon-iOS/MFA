//
//  AccountView.swift
//  MFA
//
//  Created by 이돈혁 on 12/15/26.
//

import SwiftUI

struct AccountView: View {
    @Environment(FirebaseCommunity.self) private var server
    @State private var create = false
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("계정", selection: $create) {
                        Text("로그인").tag(false)
                        Text("회원가입").tag(true)
                    }
                    .pickerStyle(.segmented)
                    TextField("이메일", text: $email)
                        .accessibilityIdentifier("loginEmail")
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("비밀번호", text: $password)
                        .accessibilityIdentifier("loginPassword")
                        .textContentType(create ? .newPassword : .password)
                } footer: {
                    if create { Text("비밀번호는 8자 이상 입력하세요. 동문 프로필을 등록하려면 초대 코드가 필요합니다.") }
                }
                Button {
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await server.login(email: email, password: password, create: create) }
                        catch { self.error = error.localizedDescription }
                    }
                } label: {
                    HStack {
                        Spacer()
                        if busy { ProgressView() } else { Text(create ? "회원가입" : "로그인").bold() }
                        Spacer()
                    }
                }
                .accessibilityIdentifier("authenticate")
                .disabled(email.isEmpty || password.count < (create ? 8 : 1))
            }
            .disabled(busy)
            .navigationTitle("MFA")
            .communityError($error)
        }
    }
}

#Preview {
    AccountView()
}
