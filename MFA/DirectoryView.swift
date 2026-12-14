//
//  DirectoryView.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import SwiftUI

struct DirectoryView: View {
    @Environment(Community.self) private var community
    @State private var search = ""
    @State private var addingMember = false

    private var results: [Member] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return community.members.filter { member in
            query.isEmpty || "\(member.nickname) \(member.cohort)기 \(member.role)"
                .localizedStandardContains(query)
        }.sorted { lhs, rhs in
            if lhs.cohort != rhs.cohort { return lhs.cohort < rhs.cohort }
            return lhs.nickname.localizedStandardCompare(rhs.nickname) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            let members = results
            List {
                if let current = community.current, members.contains(current) {
                    Section("내 프로필") { row(current) }
                }
                ForEach(members.filter { $0.id != community.current?.id }) { member in
                    row(member)
                }
            }
            .overlay {
                if members.isEmpty {
                    if community.members.isEmpty {
                        ContentUnavailableView("등록된 동문이 없습니다", systemImage: "person.2")
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
            .searchable(text: $search, prompt: "닉네임, 기수, 직군")
            .navigationTitle("동문록")
            .toolbar {
                Button("프로필 추가", systemImage: "person.badge.plus") { addingMember = true }
                    .accessibilityIdentifier("addMember")
            }
            .sheet(isPresented: $addingMember) {
                MemberEditor(member: Member())
                    .onDisappear { search = "" }
            }
        }
    }

    private func row(_ member: Member) -> some View {
        NavigationLink {
            MemberView(memberID: member.id)
        } label: {
            Label {
                MemberSummary(member: member)
            } icon: {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct MemberSummary: View {
    let member: Member

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(member.nickname).font(.headline)
            Text(member.role.isEmpty ? "\(member.cohort)기" : "\(member.cohort)기 · \(member.role)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

struct MemberView: View {
    let memberID: UUID
    @Environment(Community.self) private var community
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var errorMessage: String?

    var body: some View {
        if let member = community.members.first(where: { $0.id == memberID }) {
            let isCurrent = memberID == community.current?.id
            let posts = community.posts.filter { $0.authorID == memberID }
            List {
                Section {
                    MemberSummary(member: member)
                    if !member.bio.isEmpty { Text(member.bio) }
                    if let url = member.contactURL {
                        Text(member.email).textSelection(.enabled)
                        Button("이메일 보내기", systemImage: "envelope") {
                            openURL(url) { accepted in
                                if !accepted { errorMessage = "메일 앱을 열 수 없습니다. 이메일 주소를 복사해 주세요." }
                            }
                        }
                    } else {
                        Text("공개된 연락처가 없습니다").foregroundStyle(.secondary)
                    }
                }
                if !posts.isEmpty {
                    Section("작성한 글") {
                        ForEach(posts) { post in
                            NavigationLink {
                                PostDetailView(postID: post.id)
                            } label: {
                                Text(post.title)
                            }
                        }
                    }
                }
                if !isCurrent {
                    Section {
                        Button("이 기기에서 이 프로필로 전환") {
                            do {
                                try community.select(member)
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                        .accessibilityIdentifier("switchMember")
                    }
                }
            }
            .navigationTitle(isCurrent ? "내 프로필" : "동문 프로필")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isCurrent {
                    Button("편집") { editing = true }
                }
            }
            .sheet(isPresented: $editing) { MemberEditor(member: member) }
            .communityError($errorMessage)
        } else {
            ContentUnavailableView("프로필을 찾을 수 없습니다", systemImage: "person.crop.circle")
        }
    }
}

struct MemberEditor: View {
    @Environment(Community.self) private var community
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Member
    @State private var errorMessage: String?

    init(member: Member) {
        _draft = State(initialValue: member)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("아카데미 수료 정보") {
                    TextField("닉네임", text: $draft.nickname)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("nickname")
                    Stepper("\(draft.cohort)기", value: $draft.cohort, in: 1...999)
                }
                Section("소개") {
                    TextField("직군 (선택)", text: $draft.role)
                    TextField("자기소개 (선택)", text: $draft.bio, axis: .vertical)
                        .lineLimit(3...8)
                }
                Section {
                    TextField("이메일 (선택)", text: $draft.email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("email")
                } footer: {
                    Text("입력한 이메일 주소는 동문 프로필에 공개됩니다.")
                }
            }
            .communityError($errorMessage)
            .navigationTitle(community.members.contains { $0.id == draft.id } ? "프로필 편집" : "프로필 등록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if community.current != nil {
                        Button("취소") { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        do {
                            try community.save(draft)
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    .disabled(draft.nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveMember")
                }
            }
        }
    }
}

extension View {
    func communityError(_ message: Binding<String?>) -> some View {
        alert("오류", isPresented: .init(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

#Preview("동문록") {
    DirectoryView().environment(Community())
}

#Preview("프로필 등록") {
    MemberEditor(member: Member()).environment(Community())
}
