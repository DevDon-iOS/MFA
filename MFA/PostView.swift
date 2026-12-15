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
    @State private var commentText = ""
    @State private var replyTo: UUID?
    @State private var addedID: UUID?
    @FocusState private var composing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let post = community.posts.first(where: { $0.id == postID }) {
            let saved = community.saved.contains(post.id)
            let comments = community.comments(for: postID)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        article(post)
                        reactions(count: comments.count)
                        thread(comments)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: addedID) {
                    guard let addedID else { return }
                    withAnimation(reduceMotion ? nil : .default) {
                        proxy.scrollTo(addedID, anchor: .bottom)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { composer(comments) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(saved ? "보관 취소" : "보관", systemImage: saved ? "bookmark.fill" : "bookmark") {
                    Task {
                        do { try await community.submit { try $0.toggleBookmark(post.id) } }
                        catch { message = error.localizedDescription }
                    }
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
                    Task {
                        do {
                            try await community.submit { try $0.remove(post) }
                            dismiss()
                        } catch { message = error.localizedDescription }
                    }
                }
            }
            .sheet(isPresented: $editing) { PostEditor(post: post) { _ in } }
            .communityError($message)
        } else {
            ContentUnavailableView("삭제된 글입니다", systemImage: "doc")
        }
    }

    @ViewBuilder
    private func article(_ post: Post) -> some View {
        TimelineView(.everyMinute) { PostStatus(post: post, now: $0.date) }
        Text(post.title).font(.title2.bold())
        authorLink(post.authorID, date: post.createdAt)
            .accessibilityIdentifier("author")
        Divider()
        Text(post.body).textSelection(.enabled)
        if let url = post.url {
            Link(destination: url) {
                Label(url.host() ?? post.link, systemImage: "arrow.up.right.square")
            }
            .frame(minHeight: 44)
        }
    }

    @ViewBuilder
    private func authorLink(_ id: UUID, date: Date) -> some View {
        if let author = community.members.first(where: { $0.id == id }) {
            NavigationLink {
                MemberView(memberID: id)
            } label: {
                HStack {
                    MemberAvatar(member: author, size: 36)
                    VStack(alignment: .leading) {
                        Text("\(author.nickname) · \(author.cohort)기").font(.subheadline.bold())
                        Text(date, format: .dateTime.year().month().day().hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func reactions(count: Int) -> some View {
        let liked = community.liked(postID)
        return HStack(spacing: 24) {
            Button {
                Task {
                    do { try await community.submit { try $0.toggleLike(postID) } }
                    catch { message = error.localizedDescription }
                }
            } label: {
                Label("좋아요 \(community.likeCount(for: postID))", systemImage: liked ? "heart.fill" : "heart")
                    .frame(minHeight: 44)
            }
            .foregroundStyle(liked ? Color.pink : .primary)
            .accessibilityAddTraits(liked ? .isSelected : [])
            .accessibilityIdentifier("toggleLike")
            Button {
                composing = true
            } label: {
                Label("댓글 \(count)", systemImage: "bubble.right").frame(minHeight: 44)
            }
            .foregroundStyle(.primary)
        }
        .font(.subheadline.weight(.medium))
    }

    @ViewBuilder
    private func thread(_ comments: [Comment]) -> some View {
        let grouped = Dictionary(grouping: comments, by: \.parentID)
        ForEach(grouped[nil] ?? [], id: \.id) { root in
            Divider()
            let replies = grouped[root.id] ?? []
            row(root, hasReplies: !replies.isEmpty)
                .id(root.id)
            ForEach(replies, id: \.id) { child in
                row(child, hasReplies: false)
                    .padding(.leading, 32)
                    .id(child.id)
            }
        }
    }

    private func row(_ comment: Comment, hasReplies: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                authorLink(comment.authorID, date: comment.createdAt)
                if comment.authorID == community.current?.id {
                    DeleteCommentButton(hasReplies: hasReplies) {
                        Task {
                            do {
                                try await community.submit { try $0.deleteComment(comment.id) }
                                if replyTo == comment.id { replyTo = nil }
                            } catch { message = error.localizedDescription }
                        }
                    }
                }
            }
            Text(comment.body).textSelection(.enabled)
            if comment.parentID == nil {
                Button("답글", systemImage: "arrowshape.turn.up.left") {
                    replyTo = comment.id
                    composing = true
                }
                .font(.subheadline)
                .frame(minHeight: 44)
                .accessibilityIdentifier("reply-\(comment.body)")
            }
        }
    }

    private func composer(_ comments: [Comment]) -> some View {
        VStack(spacing: 0) {
            Divider()
            if let parent = comments.first(where: { $0.id == replyTo }),
               let author = community.members.first(where: { $0.id == parent.authorID }) {
                HStack {
                    Text("\(author.nickname)님에게 답글").font(.subheadline)
                    Spacer()
                    Button("취소") { replyTo = nil }
                        .accessibilityIdentifier("cancelReply")
                        .frame(minHeight: 44)
                }
                .padding(.horizontal)
            }
            HStack {
                TextField(replyTo == nil ? "댓글 입력" : "답글 입력", text: $commentText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .focused($composing)
                    .accessibilityIdentifier("commentBody")
                Button {
                    Task {
                        do {
                            addedID = try await community.submit { try $0.comment(commentText, on: postID, replyingTo: replyTo) }
                            commentText = ""
                            replyTo = nil
                            composing = false
                        } catch { message = error.localizedDescription }
                    }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(replyTo == nil ? "댓글 등록" : "답글 등록")
                .accessibilityIdentifier("sendComment")
                .disabled(commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
        .background(.bar)
    }
}

private struct DeleteCommentButton: View {
    let hasReplies: Bool
    let action: () -> Void
    @State private var confirming = false

    var body: some View {
        Button {
            confirming = true
        } label: {
            Image(systemName: "trash").frame(width: 44, height: 44)
        }
        .foregroundStyle(.secondary)
        .accessibilityLabel("댓글 삭제")
        .confirmationDialog(hasReplies ? "댓글과 답글을 모두 삭제할까요?" : "댓글을 삭제할까요?",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("삭제", role: .destructive, action: action)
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
                        Text("\(current.nickname) · \(current.cohort)기 이름으로 게시됩니다.")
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
                        Task {
                            do {
                                if !editing { draft.createdAt = .now }
                                try await community.submit { try $0.save(draft) }
                                onSave(draft)
                                dismiss()
                            } catch { message = error.localizedDescription }
                        }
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
