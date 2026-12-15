//
//  ActivityView.swift
//  MFA
//
//  Created by 이돈혁 on 12/15/26.
//

import SwiftUI

struct Activity: Identifiable {
    let id: UUID
    let actorID: UUID
    let date: Date
    let action: String
    var postID: UUID?
    var detail: String?
}

extension Community {
    var activities: [Activity] {
        guard let me = current?.id else { return [] }
        var items = [Activity]()
        for connection in social.connections {
            if connection.recipient == me && connection.accepted == nil {
                items.append(Activity(id: connection.id, actorID: connection.requester,
                                      date: connection.requested, action: "친구 요청"))
            } else if connection.requester == me, let accepted = connection.accepted {
                items.append(Activity(id: connection.id, actorID: connection.recipient,
                                      date: accepted, action: "친구 요청 수락"))
            }
        }
        let own = Set(posts.filter { $0.authorID == me }.map(\.id))
        let mine = Set(social.comments.filter { $0.authorID == me }.map(\.id))
        for comment in social.comments where comment.authorID != me {
            let reply = comment.parentID.map(mine.contains) ?? false
            if reply || own.contains(comment.postID) {
                items.append(Activity(id: comment.id, actorID: comment.authorID, date: comment.createdAt,
                                      action: reply ? "내 댓글에 답글" : "내 글에 댓글",
                                      postID: comment.postID, detail: comment.body))
            }
        }
        for like in social.likes where like.authorID != me && own.contains(like.postID) {
            items.append(Activity(id: like.id, actorID: like.authorID, date: like.createdAt,
                                  action: "내 글에 좋아요", postID: like.postID,
                                  detail: posts.first { $0.id == like.postID }?.title))
        }
        return items.sorted { $0.date > $1.date }
    }

    var unreadActivities: Int {
        guard let id = current?.id else { return 0 }
        let last = social.lastVisit[id] ?? .distantPast
        return activities.prefix { $0.date > last }.count
    }

    func readActivities() throws {
        guard let id = current?.id, unreadActivities > 0 else { return }
        try updateSocial { $0.lastVisit[id] = .now }
    }
}

struct ActivityView: View {
    @Environment(Community.self) private var community
    @State private var errorMessage: String?

    var body: some View {
        let items = community.activities
        NavigationStack {
            List(items) { item in
                if let actor = community.members.first(where: { $0.id == item.actorID }) {
                    NavigationLink {
                        if let id = item.postID {
                            PostDetailView(postID: id)
                        } else {
                            MemberView(memberID: actor.id)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            MemberAvatar(member: actor, size: 44)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(actor.nickname) · \(actor.cohort)기").font(.headline)
                                Text(item.action).font(.subheadline)
                                if let detail = item.detail {
                                    Text(detail).lineLimit(2).foregroundStyle(.secondary)
                                }
                                Text(item.date, style: .relative)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .accessibilityIdentifier("activity-\(item.action)")
                }
            }
            .listStyle(.plain)
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView("아직 활동이 없습니다", systemImage: "bell",
                                           description: Text("친구 요청과 내 글·댓글에 달린 반응이 표시됩니다."))
                }
            }
            .navigationTitle("활동")
            .task {
                do { try await community.submit { try $0.readActivities() } }
                catch { errorMessage = error.localizedDescription }
            }
            .communityError($errorMessage)
        }
    }
}

#Preview {
    ActivityView().environment(Community())
}
