//
//  Social.swift
//  MFA
//
//  Created by 이돈혁 on 12/15/26.
//

import Foundation

enum Friendship {
    case none, incoming, outgoing, friends
}

enum FriendAction {
    case request, accept, decline, cancel, remove
}

struct Connection: Codable, Identifiable, Equatable {
    private(set) var id = UUID()
    let requester: UUID
    let recipient: UUID
    var requested = Date()
    var accepted: Date?

    func matches(_ first: UUID, _ second: UUID) -> Bool {
        (requester == first && recipient == second) || (requester == second && recipient == first)
    }
}

struct Comment: Codable, Identifiable, Equatable {
    private(set) var id = UUID()
    let postID: UUID
    let parentID: UUID?
    let authorID: UUID
    let body: String
    var createdAt = Date()
}

struct Like: Codable, Identifiable, Equatable {
    private(set) var id = UUID()
    let postID: UUID
    let authorID: UUID
    var createdAt = Date()
}

struct SocialData: Codable {
    var connections: [Connection] = []
    var comments: [Comment] = []
    var likes: [Like] = []
    var lastVisit: [UUID: Date] = [:]
}

extension Community {
    var incomingCount: Int {
        social.connections.filter { $0.recipient == current?.id && $0.accepted == nil }.count
    }

    func friendship(with other: UUID) -> Friendship {
        guard let me = current?.id,
              let pair = social.connections.first(where: { $0.matches(me, other) }) else { return .none }
        if pair.accepted != nil { return .friends }
        return me == pair.requester ? .outgoing : .incoming
    }

    func respond(_ action: FriendAction, to other: UUID) throws {
        guard let me = current?.id, me != other, members.contains(where: { $0.id == other }) else {
            throw CommunityError.unavailable
        }
        switch (friendship(with: other), action) {
        case (.none, .request):
            try updateSocial { $0.connections.append(Connection(requester: me, recipient: other)) }
        case (.incoming, .accept):
            guard let index = social.connections.firstIndex(where: { $0.matches(me, other) }) else {
                throw CommunityError.unavailable
            }
            try updateSocial { $0.connections[index].accepted = .now }
        case (.incoming, .decline), (.outgoing, .cancel), (.friends, .remove):
            try updateSocial { $0.connections.removeAll { $0.matches(me, other) } }
        default:
            throw CommunityError.unavailable
        }
    }

    var commentedPosts: [Post] {
        guard let me = current?.id else { return [] }
        let ids = Set(social.comments.lazy.filter { $0.authorID == me }.map(\.postID))
        return posts.filter { ids.contains($0.id) }
    }

    func comments(for postID: UUID) -> [Comment] {
        social.comments.filter { $0.postID == postID }
    }

    @discardableResult
    func comment(_ text: String, on postID: UUID, replyingTo parentID: UUID? = nil) throws -> UUID {
        guard let me = current?.id, posts.contains(where: { $0.id == postID }) else {
            throw CommunityError.unavailable
        }
        if let parentID {
            guard social.comments.contains(where: {
                $0.id == parentID && $0.postID == postID && $0.parentID == nil
            }) else { throw CommunityError.unavailable }
        }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { throw CommunityError.emptyText }
        let item = Comment(postID: postID, parentID: parentID, authorID: me, body: body)
        try updateSocial { $0.comments.append(item) }
        return item.id
    }

    func deleteComment(_ id: UUID) throws {
        guard social.comments.contains(where: { $0.id == id && $0.authorID == current?.id }) else {
            throw CommunityError.unavailable
        }
        try updateSocial { $0.comments.removeAll { $0.id == id || $0.parentID == id } }
    }

    func likeCount(for postID: UUID) -> Int {
        social.likes.filter { $0.postID == postID }.count
    }

    func liked(_ postID: UUID) -> Bool {
        social.likes.contains { $0.postID == postID && $0.authorID == current?.id }
    }

    func toggleLike(_ postID: UUID) throws {
        guard let me = current?.id, posts.contains(where: { $0.id == postID }) else {
            throw CommunityError.unavailable
        }
        if liked(postID) {
            try updateSocial { $0.likes.removeAll { $0.postID == postID && $0.authorID == me } }
        } else {
            try updateSocial { $0.likes.append(Like(postID: postID, authorID: me)) }
        }
    }
}
