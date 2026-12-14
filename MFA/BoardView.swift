//
//  BoardView.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import SwiftUI

struct BoardView: View {
    let savedOnly: Bool
    @Environment(Community.self) private var community
    @State private var topic: Topic?
    @State private var query = ""
    @State private var openOnly = false
    @State private var draft: Post?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    HStack {
                        filter(nil)
                        ForEach(Topic.allCases, id: \.self) { filter($0) }
                    }
                    .padding(.horizontal)
                }
                .scrollIndicators(.hidden)
                .padding(.vertical, 6)
                TimelineView(.everyMinute) { context in
                    list(now: context.date)
                }
            }
            .navigationTitle(savedOnly ? "보관함" : "게시판")
            .searchable(text: $query, prompt: "제목, 내용, 작성자")
            .toolbar {
                Menu {
                    Toggle("모집 중인 글만", isOn: $openOnly)
                } label: {
                    Label("필터", systemImage: openOnly
                          ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                if !savedOnly, let current = community.current {
                    Button("글쓰기", systemImage: "square.and.pencil") {
                        draft = Post(authorID: current.id, topic: topic ?? (openOnly ? .hiring : .discussion))
                    }
                    .accessibilityIdentifier("compose")
                }
            }
            .onChange(of: openOnly) {
                if openOnly, topic?.supportsDeadline == false { topic = nil }
            }
            .sheet(item: $draft) { post in
                PostEditor(post: post) { published in
                    query = ""
                    openOnly = false
                    if topic != nil { topic = published.topic }
                }
            }
        }
    }

    private func filter(_ value: Topic?) -> some View {
        let selected = value == topic
        return Button {
            topic = value
            if value?.supportsDeadline == false { openOnly = false }
        } label: {
            Text(value?.title ?? "전체")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(selected ? Color(uiColor: .systemBackground) : .primary)
                .background(selected ? Color.primary : Color(uiColor: .secondarySystemBackground), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func list(now: Date) -> some View {
        let results = community.results(topic: topic, query: query, savedOnly: savedOnly,
                                        openOnly: openOnly, now: now)
        if results.isEmpty {
            if !query.isEmpty {
                ContentUnavailableView.search(text: query)
            } else if openOnly {
                ContentUnavailableView("모집 중인 글이 없습니다", systemImage: "calendar")
            } else if savedOnly {
                ContentUnavailableView("보관한 글이 없습니다", systemImage: "bookmark",
                                       description: Text("글에서 책갈피를 눌러 보관하세요."))
            } else {
                ContentUnavailableView("아직 글이 없습니다", systemImage: "square.and.pencil",
                                       description: Text("오른쪽 위에서 첫 글을 작성하세요."))
            }
        } else {
            let saved = community.saved
            List(results) { post in
                NavigationLink {
                    PostDetailView(postID: post.id)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            PostStatus(post: post, now: now)
                            Spacer()
                            if saved.contains(post.id) {
                                Image(systemName: "bookmark.fill")
                                    .foregroundStyle(.tint)
                                    .accessibilityLabel("보관됨")
                            }
                        }
                        Text(post.title).font(.headline).lineLimit(2)
                        Text(post.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        if let author = community.members.first(where: { $0.id == post.authorID }) {
                            Text("\(author.nickname) · \(author.cohort)기 · \(post.createdAt, style: .date)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .accessibilityIdentifier("post-\(post.title)")
            }
            .listStyle(.plain)
        }
    }
}

struct PostStatus: View {
    let post: Post
    let now: Date

    var body: some View {
        HStack {
            Text(post.topic.title)
                .foregroundStyle(.tint)
            if let date = post.deadline {
                if post.expired(on: now) {
                    Text("마감").foregroundStyle(.secondary)
                } else {
                    Text("\(date, style: .date)까지")
                }
            }
        }
        .font(.subheadline.weight(.medium))
    }
}

#Preview {
    BoardView(savedOnly: false).environment(Community())
}
