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

struct Connection: Codable, Identifiable {
    private(set) var id = UUID()
    let requester: UUID
    let recipient: UUID
    var requested = Date()
    var accepted: Date?

    func matches(_ first: UUID, _ second: UUID) -> Bool {
        (requester == first && recipient == second) || (requester == second && recipient == first)
    }
}

struct Comment: Codable, Identifiable {
    private(set) var id = UUID()
    let postID: UUID
    let parentID: UUID?
    let authorID: UUID
    let body: String
    var createdAt = Date()
}

struct Like: Codable, Identifiable {
    private(set) var id = UUID()
    let postID: UUID
    let authorID: UUID
    var createdAt = Date()
}

struct DirectMessage: Codable, Identifiable, Equatable {
    private(set) var id = UUID()
    let senderID: UUID
    let recipientID: UUID
    let body: String
    var createdAt = Date()
    var isRead = false

    func partner(of member: UUID) -> UUID? {
        if senderID == member { return recipientID }
        if recipientID == member { return senderID }
        return nil
    }
}

struct SocialData: Codable {
    var connections: [Connection] = []
    var messages: [DirectMessage] = []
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

    var threads: [Member] {
        guard let me = current?.id else { return [] }
        var seen = Set<UUID>()
        return social.messages.reversed().compactMap { message in
            guard let id = message.partner(of: me), seen.insert(id).inserted else { return nil }
            return members.first { $0.id == id }
        }
    }

    func messages(with other: UUID) -> [DirectMessage] {
        guard let me = current?.id else { return [] }
        return social.messages.filter { $0.partner(of: me) == other }
    }

    func unreadCount(from other: UUID? = nil) -> Int {
        let me = current?.id
        return social.messages.filter {
            !$0.isRead && $0.recipientID == me && (other == nil || $0.senderID == other)
        }.count
    }

    func markRead(from other: UUID) throws {
        guard let me = current?.id, unreadCount(from: other) > 0 else { return }
        try updateSocial { data in
            for index in data.messages.indices {
                let item = data.messages[index]
                if item.senderID == other && item.recipientID == me { data.messages[index].isRead = true }
            }
        }
    }

    func send(_ text: String, to recipient: UUID) throws {
        guard let me = current?.id, friendship(with: recipient) == .friends else {
            throw CommunityError.friendsOnly
        }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { throw CommunityError.emptyText }
        try updateSocial {
            $0.messages.append(DirectMessage(senderID: me, recipientID: recipient, body: body))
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
