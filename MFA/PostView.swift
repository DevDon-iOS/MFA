//
//  PostView.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import SwiftUI

struct PostDetailView: View {
    let postID: UUID
    @Environment(Community.self) private var community
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirming = false
    @State private var message: String?

    var body: some View {
        if let post = community.posts.first(where: { $0.id == postID }) {
            let saved = community.saved.contains(post.id)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TimelineView(.everyMinute) { PostStatus(post: post, now: $0.date) }
                    Text(post.title).font(.title2.bold())
                    if let author = community.members.first(where: { $0.id == post.authorID }) {
                        NavigationLink {
                            MemberView(memberID: author.id)
                        } label: {
                            HStack {
                                Image(systemName: "person.crop.circle").font(.title)
                                VStack(alignment: .leading) {
                                    Text("\(author.nickname) · \(author.cohort)기").font(.headline)
                                    Text(post.createdAt, style: .date).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("author")
                    }
                    Divider()
                    Text(post.body).textSelection(.enabled)
                    if let url = post.url {
                        Link(destination: url) {
                            Label(url.host() ?? post.link, systemImage: "arrow.up.right.square")
                        }
                        .frame(minHeight: 44)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(saved ? "보관 취소" : "보관", systemImage: saved ? "bookmark.fill" : "bookmark") {
                    do { try community.toggleBookmark(post.id) }
                    catch { message = error.localizedDescription }
                }
                .accessibilityIdentifier("toggleBookmark")
                if post.authorID == community.current?.id {
                    Menu("글 관리", systemImage: "ellipsis") {
                        Button("수정", systemImage: "pencil") { editing = true }
                        Button("삭제", systemImage: "trash", role: .destructive) { confirming = true }
                    }
                }
            }
            .confirmationDialog("글을 삭제할까요?", isPresented: $confirming, titleVisibility: .visible) {
                Button("삭제", role: .destructive) {
                    do {
                        try community.remove(post)
                        dismiss()
                    } catch { message = error.localizedDescription }
                }
            }
            .sheet(isPresented: $editing) { PostEditor(post: post) { _ in } }
            .communityError($message)
        } else {
            ContentUnavailableView("삭제된 글입니다", systemImage: "doc")
        }
    }
}

struct PostEditor: View {
    @Environment(Community.self) private var community
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Post
    @State private var message: String?
    @State private var discard = false
    private let original: Post
    private let onSave: (Post) -> Void

    init(post: Post, onSave: @escaping (Post) -> Void) {
        original = post
        _draft = State(initialValue: post)
        self.onSave = onSave
    }

    var body: some View {
        let editing = community.posts.contains { $0.id == draft.id }
        NavigationStack {
            Form {
                Section {
                    Picker("게시판", selection: $draft.topic) {
                        ForEach(Topic.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if draft.topic.supportsDeadline {
                        Toggle("마감일 설정", isOn: Binding(
                            get: { draft.deadline != nil },
                            set: { draft.deadline = $0 ? Date.now : nil }
                        ))
                        if let date = Binding($draft.deadline) {
                            DatePicker("마감일", selection: date, displayedComponents: .date)
                        }
                    }
                }
                Section {
                    TextField("제목", text: $draft.title)
                        .accessibilityIdentifier("postTitle")
                    TextField("내용", text: $draft.body, axis: .vertical)
                        .lineLimit(6...)
                        .accessibilityIdentifier("postBody")
                    TextField("https:// 링크 (선택)", text: $draft.link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    if let current = community.current {
                        Text("\(current.nickname) · \(current.cohort)기 이름으로 이 기기에 저장됩니다.")
                    }
                }
            }
            .navigationTitle(editing ? "글 수정" : "글쓰기")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(draft != original)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if draft == original { dismiss() } else { discard = true }
                    }
                    .confirmationDialog("작성한 내용을 버릴까요?", isPresented: $discard, titleVisibility: .visible) {
                        Button("버리기", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        do {
                            if !editing { draft.createdAt = .now }
                            try community.save(draft)
                            onSave(draft)
                            dismiss()
                        } catch { message = error.localizedDescription }
                    }
                    .disabled([draft.title, draft.body].contains {
                        $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    })
                    .accessibilityIdentifier("savePost")
                }
            }
            .communityError($message)
        }
    }
}

#Preview {
    PostEditor(post: Post(authorID: UUID(), topic: .hiring)) { _ in }
        .environment(Community())
}
