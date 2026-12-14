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
