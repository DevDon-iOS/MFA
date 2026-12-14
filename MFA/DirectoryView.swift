//
//  DirectoryView.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct DirectoryView: View {
    var body: some View {
        NavigationStack {
            MemberDirectory().navigationTitle("동문록")
        }
    }
}

private enum DirectoryScope {
    case all, friends, requests
}

private struct MemberDirectory: View {
    @Environment(Community.self) private var community
    @State private var scope: DirectoryScope
    @State private var search = ""

    init(scope: DirectoryScope = .all) {
        _scope = State(initialValue: scope)
    }

    private var results: [Member] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentID = community.current?.id
        return community.members.filter { member in
            guard member.id != currentID else { return false }
            let fields = [member.nickname, "\(member.cohort)기", member.role, member.company]
            return query.isEmpty || fields.contains { $0.localizedStandardContains(query) }
        }.sorted { lhs, rhs in
            if lhs.cohort != rhs.cohort { return lhs.cohort < rhs.cohort }
            return lhs.nickname.localizedStandardCompare(rhs.nickname) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("동문 보기", selection: $scope) {
                Text("전체").tag(DirectoryScope.all)
                Text("친구").tag(DirectoryScope.friends)
                Text(community.incomingCount > 0 ? "요청 \(community.incomingCount)" : "요청")
                    .tag(DirectoryScope.requests)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)
            content(results)
        }
        .searchable(text: $search, prompt: "닉네임, 기수, 직군, 회사")
        .navigationDestination(for: UUID.self) { MemberView(memberID: $0) }
    }

    @ViewBuilder
    private func content(_ members: [Member]) -> some View {
        switch scope {
        case .all:
            if members.isEmpty {
                empty("다른 동문이 없습니다", icon: "person.2",
                      detail: "내 프로필에서 이 기기에 다른 프로필을 추가할 수 있습니다.")
            } else {
                List { rows(members) }.listStyle(.plain)
            }
        case .friends:
            let friends = members.filter { community.friendship(with: $0.id) == .friends }
            if friends.isEmpty {
                empty("아직 친구가 없습니다", icon: "person.2",
                      detail: "동문 프로필에서 친구 요청을 보내세요.")
            } else {
                List { rows(friends) }.listStyle(.plain)
            }
        case .requests:
            let incoming = members.filter { community.friendship(with: $0.id) == .incoming }
            let outgoing = members.filter { community.friendship(with: $0.id) == .outgoing }
            if incoming.isEmpty && outgoing.isEmpty {
                empty("친구 요청이 없습니다", icon: "person.badge.plus")
            } else {
                List {
                    if !incoming.isEmpty { Section("받은 요청") { rows(incoming) } }
                    if !outgoing.isEmpty { Section("보낸 요청") { rows(outgoing) } }
                }
                .listStyle(.plain)
            }
        }
    }

    private func rows(_ members: [Member]) -> some View {
        ForEach(members) { member in
            NavigationLink(value: member.id) { MemberSummary(member: member) }
                .accessibilityIdentifier("member-\(member.nickname)")
        }
    }

    @ViewBuilder
    private func empty(_ title: String, icon: String, detail: String? = nil) -> some View {
        if search.isEmpty {
            ContentUnavailableView {
                Label(title, systemImage: icon)
            } description: {
                if let detail { Text(detail) }
            }
        } else {
            ContentUnavailableView.search(text: search)
        }
    }
}

struct MemberAvatar: View {
    let member: Member
    let size: CGFloat

    var body: some View {
        Group {
            if let data = member.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Circle().fill(.quaternary)
                    .overlay {
                        Text(String(member.nickname.prefix(1)))
                            .font(.system(size: size * 0.42, weight: .medium))
                            .foregroundStyle(.secondary)
                        if member.nickname.isEmpty {
                            Image(systemName: "person.fill").foregroundStyle(.secondary)
                        }
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

private struct MemberSummary: View {
    let member: Member
    var size: CGFloat = 44

    var body: some View {
        HStack(spacing: 14) {
            MemberAvatar(member: member, size: size)
            VStack(alignment: .leading, spacing: 4) {
                Text(member.nickname).font(.headline)
                Text(["\(member.cohort)기", member.role, member.company]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct ProfileHeader: View {
    let member: Member

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MemberSummary(member: member, size: 72)
            if !member.bio.isEmpty { Text(member.bio) }
            if member.contactURL != nil {
                Text(member.email).textSelection(.enabled).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct MyProfileView: View {
    @Environment(Community.self) private var community
    @State private var draft: Member?
    @State private var switching = false

    var body: some View {
        NavigationStack {
            List {
                if let member = community.current {
                    Section {
                        ProfileHeader(member: member)
                        Button("프로필 편집", systemImage: "pencil") { draft = member }
                            .accessibilityIdentifier("editMember")
                    }
                    Section {
                        NavigationLink {
                            MemberDirectory(scope: .friends)
                                .navigationTitle("친구")
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            let count = community.members.filter { community.friendship(with: $0.id) == .friends }.count
                            LabeledContent {
                                Text("\(count)명")
                            } label: {
                                Label("친구", systemImage: "person.2")
                            }
                        }
                        NavigationLink {
                            BoardView(savedOnly: true)
                        } label: {
                            Label("보관한 글", systemImage: "bookmark")
                        }
                        .accessibilityIdentifier("savedPosts")
                        NavigationLink {
                            ActivityPosts(comments: false)
                        } label: {
                            Label("내가 쓴 글", systemImage: "doc.text")
                        }
                        NavigationLink {
                            ActivityPosts(comments: true)
                        } label: {
                            Label("댓글을 단 글", systemImage: "bubble.left")
                        }
                    }
                }
                Section("이 기기의 프로필") {
                    Button("프로필 추가", systemImage: "person.badge.plus") { draft = Member() }
                        .accessibilityIdentifier("addMember")
                    Button("프로필 전환", systemImage: "arrow.triangle.2.circlepath") { switching = true }
                        .disabled(community.members.count < 2)
                        .accessibilityIdentifier("switchMember")
                }
            }
            .navigationTitle("내 프로필")
            .sheet(item: $draft) { MemberEditor(member: $0) }
            .sheet(isPresented: $switching) { ProfilePicker() }
        }
    }
}

private struct ProfilePicker: View {
    @Environment(Community.self) private var community
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List(community.members) { member in
                let selected = member.id == community.current?.id
                Button {
                    do {
                        try community.select(member)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                } label: {
                    HStack {
                        MemberSummary(member: member)
                        Spacer()
                        if selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(selected)
                .accessibilityIdentifier("switch-\(member.nickname)")
            }
            .navigationTitle("프로필 전환")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
            }
            .communityError($errorMessage)
        }
    }
}

private struct ActivityPosts: View {
    let comments: Bool
    @Environment(Community.self) private var community

    var body: some View {
        let posts = comments ? community.commentedPosts : community.posts.filter { $0.authorID == community.current?.id }
        List { PostLinks(posts: posts) }
            .overlay {
                if posts.isEmpty {
                    ContentUnavailableView(comments ? "댓글을 단 글이 없습니다" : "작성한 글이 없습니다",
                                           systemImage: comments ? "bubble.left" : "doc.text")
                }
            }
            .navigationTitle(comments ? "댓글을 단 글" : "내가 쓴 글")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PostLinks: View {
    let posts: [Post]

    var body: some View {
        ForEach(posts) { post in
            NavigationLink {
                PostDetailView(postID: post.id)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(post.title).font(.headline).lineLimit(2)
                    Text("\(post.topic.title) · \(post.createdAt, style: .date)")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("post-\(post.title)")
        }
    }
}

struct MemberView: View {
    let memberID: UUID
    @Environment(Community.self) private var community
    @Environment(\.openURL) private var openURL
    @State private var errorMessage: String?
    @State private var confirming = false

    var body: some View {
        if let member = community.members.first(where: { $0.id == memberID }) {
            let posts = community.posts.filter { $0.authorID == memberID }
            List {
                Section {
                    ProfileHeader(member: member)
                    if memberID != community.current?.id {
                        contactActions
                        if let url = member.contactURL {
                            Button("이메일 보내기", systemImage: "envelope") {
                                openURL(url) { accepted in
                                    if !accepted {
                                        errorMessage = "메일 앱을 열 수 없습니다. 이메일 주소를 복사해 주세요."
                                    }
                                }
                            }
                        }
                    }
                }
                Section("작성한 글") {
                    if posts.isEmpty {
                        Text("작성한 글이 없습니다").foregroundStyle(.secondary)
                    } else {
                        PostLinks(posts: posts)
                    }
                }
            }
            .navigationTitle("동문 프로필")
            .navigationBarTitleDisplayMode(.inline)
            .communityError($errorMessage)
        } else {
            ContentUnavailableView("프로필을 찾을 수 없습니다", systemImage: "person.crop.circle")
        }
    }

    @ViewBuilder
    private var contactActions: some View {
        switch community.friendship(with: memberID) {
        case .none:
            Button("친구 요청", systemImage: "person.badge.plus") { respond(.request) }
                .accessibilityIdentifier("requestFriend")
        case .incoming:
            Button("친구 요청 수락", systemImage: "checkmark") { respond(.accept) }
                .accessibilityIdentifier("acceptFriend")
            confirm("요청 거절", question: "친구 요청을 거절할까요?", action: .decline)
        case .outgoing:
            confirm("친구 요청 취소", question: "보낸 친구 요청을 취소할까요?", action: .cancel)
        case .friends:
            NavigationLink {
                ConversationView(memberID: memberID)
            } label: {
                Label("메시지 보내기", systemImage: "bubble.left")
            }
            .accessibilityIdentifier("chatFriend")
            confirm("친구 삭제", question: "친구 목록에서 삭제할까요?", action: .remove)
        }
    }

    private func confirm(_ title: String, question: String, action: FriendAction) -> some View {
        Button(title, role: .destructive) { confirming = true }
            .confirmationDialog(question, isPresented: $confirming, titleVisibility: .visible) {
                Button(title, role: .destructive) { respond(action) }
                Button("닫기", role: .cancel) {}
            }
    }

    private func respond(_ action: FriendAction) {
        do {
            try community.respond(action, to: memberID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct MemberEditor: View {
    @Environment(Community.self) private var community
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Member
    @State private var selection: PhotosPickerItem?
    @State private var errorMessage: String?

    init(member: Member) {
        _draft = State(initialValue: member)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        MemberAvatar(member: draft, size: 64)
                        let label = draft.photo == nil ? "사진 선택" : "사진 변경"
                        PhotosPicker(selection: $selection, matching: .images) {
                            Text(label)
                        }
                        .accessibilityIdentifier("selectPhoto")
                        if selection != nil {
                            ProgressView().accessibilityLabel("사진 불러오는 중")
                        } else if draft.photo != nil {
                            Spacer()
                            Button("삭제", role: .destructive) { draft.photo = nil }
                                .accessibilityLabel("사진 삭제")
                        }
                    }
                    .buttonStyle(.borderless)
                }
                Section("아카데미 수료 정보") {
                    TextField("닉네임", text: $draft.nickname)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("nickname")
                    Stepper("\(draft.cohort)기", value: $draft.cohort, in: 1...999)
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
                Section("소개") {
                    TextField("직군 (선택)", text: $draft.role)
                        .accessibilityIdentifier("role")
                    TextField("회사 (선택)", text: $draft.company)
                        .accessibilityIdentifier("company")
                    TextField("자기소개 (선택)", text: $draft.bio, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("bio")
                }
            }
            .task(id: selection) {
                guard let item = selection else { return }
                defer { if item == selection { selection = nil } }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          let photo = await Self.thumbnail(data) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    try Task.checkCancellation()
                    draft.photo = photo
                } catch {
                    if !Task.isCancelled { errorMessage = "사진을 불러오지 못했습니다. 다른 사진을 선택해 주세요." }
                }
            }
            .communityError($errorMessage)
            .navigationTitle(community.current?.id == draft.id ? "프로필 편집" : "프로필 등록")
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
                    .disabled(selection != nil || draft.nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveMember")
                }
            }
        }
    }

    nonisolated private static func thumbnail(_ data: Data) async -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 384
        ]
        guard !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let output = CFDataCreateMutable(nil, 0),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        let properties = [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination), CFDataGetLength(output) <= 200_000 else { return nil }
        return output as Data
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

#Preview("내 프로필") {
    MyProfileView().environment(Community())
}

#Preview("프로필 등록") {
    MemberEditor(member: Member()).environment(Community())
}
