//
//  CommunityTests.swift
//  MFATests
//
//  Created by 이돈혁 on 12/14/26.
//

import Foundation
import Testing
@testable import MFA

@MainActor
struct CommunityTests {
    @Test func appleRequestsHaveIndependentChallenges() throws {
        let first = AppleLoginRequest()
        let second = AppleLoginRequest()
        #expect(first.nonce != second.nonce)
        #expect(first.digest != second.digest)
        #expect(first.digest.count == 64)
        #expect(first.digest.allSatisfy { $0.isHexDigit && !$0.isUppercase })
        #expect(throws: ServerError.invalidLogin) { try first.token(from: nil) }
        #expect(throws: ServerError.invalidLogin) { try first.token(from: Data()) }
        #expect(throws: ServerError.invalidLogin) { try first.token(from: Data([0xff])) }
        #expect(try first.token(from: Data("valid".utf8)) == "valid")
    }

    @Test func validateProfileBeforeInvitation() throws {
        let community = Community()
        var member = Member(nickname: String(repeating: "가", count: 40), cohort: 999)
        try community.save(member)
        member.nickname += "나"
        #expect(throws: CommunityError.profileLimit) { try community.save(member) }
        member.cohort = 1000
        #expect(throws: CommunityError.invalidProfile) { try community.save(member) }
        #expect(community.current?.nickname.count == 40)
    }

    @Test func friendshipRequiresConsent() throws {
        let community = Community()
        let a = Member(nickname: "June")
        let b = Member(nickname: "Rin")
        try community.save(b)
        try community.save(a)
        #expect(throws: CommunityError.unavailable) { try community.respond(.request, to: a.id) }
        try community.respond(.request, to: b.id)
        #expect(community.friendship(with: b.id) == .outgoing)
        #expect(throws: CommunityError.unavailable) { try community.respond(.accept, to: b.id) }
        try community.respond(.cancel, to: b.id)
        try community.select(b)
        #expect(community.incomingCount == 0)
        try community.respond(.request, to: a.id)
        try community.select(a)
        #expect(community.incomingCount == 1)
        #expect(throws: CommunityError.unavailable) { try community.respond(.request, to: b.id) }
        try community.respond(.decline, to: b.id)
        #expect(community.activities.isEmpty)
        #expect(community.friendship(with: b.id) == .none)
    }

    @Test func acceptedFriendshipAndActivityPersist() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let community = try Community(file: file)
        let a = Member(nickname: "June")
        let b = Member(nickname: "Rin")
        try community.save(b)
        try community.save(a)
        try community.respond(.request, to: b.id)
        try community.select(b)
        try community.respond(.accept, to: a.id)
        #expect(community.friendship(with: a.id) == .friends)
        #expect(community.incomingCount == 0)
        try community.select(a)
        let restored = try Community(file: file)
        #expect(restored.friendship(with: b.id) == .friends)
        #expect(restored.unreadActivities == 1)
        try restored.readActivities()
        #expect(restored.unreadActivities == 0)
        try restored.respond(.remove, to: b.id)
        try restored.select(b)
        #expect(restored.friendship(with: a.id) == .none)
    }

    @Test func repliesAndReactionsFollowTheirPost() throws {
        let community = Community()
        let a = Member(nickname: "June")
        let b = Member(nickname: "Rin")
        try community.save(a)
        let post = Post(authorID: a.id, title: "팀원 모집", body: "디자인")
        let other = Post(authorID: a.id, title: "채용", body: "iOS")
        try community.save(post)
        try community.save(other)
        try community.save(b)
        try community.toggleLike(post.id)
        let root = try community.comment("참여할게요", on: post.id)
        #expect(community.commentedPosts == [post])
        try community.select(a)
        #expect(community.unreadActivities == 2)
        #expect(throws: CommunityError.unavailable) { try community.deleteComment(root) }
        #expect(throws: CommunityError.unavailable) {
            try community.comment("다른 글", on: other.id, replyingTo: root)
        }
        let reply = try community.comment("좋아요", on: post.id, replyingTo: root)
        #expect(throws: CommunityError.unavailable) {
            try community.comment("깊이 제한", on: post.id, replyingTo: reply)
        }
        try community.select(b)
        #expect(community.activities.map(\.id) == [reply])
        try community.deleteComment(root)
        #expect(community.comments(for: post.id).isEmpty)
        try community.comment("다시 신청", on: post.id)
        try community.select(a)
        try community.remove(post)
        #expect(community.activities.isEmpty)
        #expect(community.comments(for: post.id).isEmpty)
        #expect(community.likeCount(for: post.id) == 0)
    }

    @Test func oldProfilesAndBookmarksSurviveUpgrade() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let id = UUID()
        let post = Post(authorID: id, title: "기존 글", body: "내용")
        let old: [String: Any] = [
            "activeID": id.uuidString,
            "members": [["id": id.uuidString, "nickname": "Rin", "cohort": 1, "email": "", "role": "", "bio": ""]],
            "posts": try JSONSerialization.jsonObject(with: JSONEncoder().encode([post])),
            "bookmarks": [id.uuidString, [post.id.uuidString]]
        ]
        try JSONSerialization.data(withJSONObject: old).write(to: file)
        let community = try Community(file: file)
        var member = try #require(community.current)
        #expect(member.company.isEmpty && member.photo == nil)
        member.company = "Studio"
        try community.save(member)
        try community.toggleLike(post.id)
        let restored = try Community(file: file)
        #expect(restored.current?.company == "Studio")
        #expect(restored.saved == [post.id])
        #expect(restored.liked(post.id))
    }

    @Test func persistedPostsAndPrivateBookmarks() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let writer = Member(nickname: "June", email: "june+hello@example.com")
        let reader = Member(nickname: "Lin")
        let store = try Community(file: file)
        try store.save(writer)
        let post = Post(authorID: writer.id, topic: .hiring, title: " iOS ", body: "서울", deadline: .now)
        try store.save(post)
        try store.save(reader)
        try store.toggleBookmark(post.id)

        let restored = try Community(file: file)
        #expect(restored.current == reader)
        #expect(restored.posts.first?.title == "iOS")
        #expect(restored.saved == [post.id])
        #expect(restored.results(topic: .hiring, query: "june", savedOnly: true,
                                 openOnly: true, now: .now).first?.id == post.id)
        #expect(throws: CommunityError.unavailable) { try restored.remove(post) }
        #expect(throws: CommunityError.unavailable) { try restored.save(post) }
        try restored.select(writer)
        #expect(restored.saved.isEmpty)
        var edited = post
        edited.topic = .showcase
        try restored.save(edited)
        #expect(restored.posts.count == 1)
        #expect(restored.posts.first?.deadline == nil)
        try restored.remove(post)
        try restored.select(reader)
        #expect(restored.saved.isEmpty)
        #expect(try Community(file: file).posts.isEmpty)
    }

    @Test func inclusiveDeadlineAndSearch() throws {
        let store = Community()
        let author = Member(nickname: "Lee")
        try store.save(author)
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: .now)
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: day))
        try store.save(Post(authorID: author.id, topic: .team, title: "모집", body: "디자인", deadline: day))
        try store.save(Post(authorID: author.id, topic: .showcase, title: "신작", body: "디자인"))
        #expect(store.results(topic: nil, query: "디자인", savedOnly: false,
                              openOnly: true, now: tomorrow.addingTimeInterval(-1)).count == 1)
        #expect(store.results(topic: .team, query: "", savedOnly: false,
                              openOnly: true, now: tomorrow).isEmpty)
        #expect(store.results(topic: .team, query: "디자인", savedOnly: false,
                              openOnly: false, now: tomorrow).count == 1)
    }

    @Test func validationAndContactPrivacy() throws {
        let store = Community()
        let member = Member(nickname: "June")
        #expect(member.contactURL == nil)
        try store.save(member)
        #expect(throws: CommunityError.duplicate) { try store.save(Member(nickname: " june ")) }
        #expect(throws: CommunityError.invalidEmail) {
            try store.save(Member(nickname: "Ray", email: "a@example.com?bcc=b@example.com"))
        }
        #expect(Member(email: "a+b@example.org").contactURL?.scheme == "mailto")
        #expect(throws: CommunityError.incomplete) {
            try store.save(Post(authorID: member.id, title: " ", body: "내용"))
        }
        #expect(throws: CommunityError.invalidLink) {
            try store.save(Post(authorID: member.id, title: "글", body: "내용", link: "file:///tmp"))
        }
        #expect(store.posts.isEmpty)
    }

    @Test func corruptArchiveIsPreserved() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = Data("broken".utf8)
        try data.write(to: file)
        #expect(throws: DecodingError.self) { try Community(file: file) }
        #expect(try Data(contentsOf: file) == data)
    }
}
