//
//  Community.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import Foundation
import Observation

struct Member: Codable, Hashable, Identifiable {
    var id = UUID()
    var nickname = ""
    var cohort = 1
    var role = ""
    var bio = ""
    var email = ""
    var company = ""
    var photo: Data?

    var contactURL: URL? {
        guard email.wholeMatch(of: /[A-Za-z0-9_+.-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/) != nil else { return nil }
        return URL(string: "mailto:\(email)")
    }
}

extension Member {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        nickname = try values.decode(String.self, forKey: .nickname)
        cohort = try values.decode(Int.self, forKey: .cohort)
        role = try values.decode(String.self, forKey: .role)
        bio = try values.decode(String.self, forKey: .bio)
        email = try values.decode(String.self, forKey: .email)
        company = try values.decodeIfPresent(String.self, forKey: .company) ?? ""
        photo = try values.decodeIfPresent(Data.self, forKey: .photo)
    }
}

enum Topic: String, Codable, CaseIterable {
    case news, hiring, team, showcase, discussion

    var title: String {
        switch self {
        case .news: "소식"
        case .hiring: "채용"
        case .team: "팀원 모집"
        case .showcase: "작품 소개"
        case .discussion: "자유"
        }
    }

    var supportsDeadline: Bool { self == .hiring || self == .team }
}

struct Post: Codable, Identifiable, Equatable {
    private(set) var id = UUID()
    let authorID: UUID
    var topic: Topic = .discussion
    var title = ""
    var body = ""
    var link = ""
    var deadline: Date?
    var createdAt = Date()

    var url: URL? {
        guard let url = URL(string: link, encodingInvalidCharacters: false),
              url.scheme?.lowercased() == "https", url.host()?.isEmpty == false,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    func expired(on date: Date, calendar: Calendar = .current) -> Bool {
        guard let deadline else { return false }
        return calendar.compare(deadline, to: date, toGranularity: .day) == .orderedAscending
    }
}

enum CommunityError: String, LocalizedError {
    case invalidProfile = "닉네임과 기수를 확인해 주세요."
    case profileLimit = "닉네임은 40자, 직군은 80자, 회사는 100자, 소개는 1,000자까지 입력할 수 있습니다."
    case invalidEmail = "이메일 주소를 확인해 주세요."
    case duplicate = "같은 기수에 이미 사용 중인 닉네임입니다."
    case unavailable = "현재 프로필로 진행할 수 없습니다."
    case incomplete = "제목과 내용을 입력해 주세요."
    case invalidLink = "https://로 시작하는 링크를 입력해 주세요."
    case emptyText = "내용을 입력해 주세요."
    case write = "기기에 저장하지 못했습니다. 저장 공간을 확인하고 다시 시도해 주세요."

    var errorDescription: String? { rawValue }
}

@MainActor @Observable
final class Community {
    struct Archive: Codable {
        var members: [Member] = []
        var activeID: UUID?
        var posts: [Post] = []
        var bookmarks: [UUID: Set<UUID>] = [:]
        var social: SocialData?
    }

    var archive = Archive()
    weak var server: FirebaseCommunity?

    func submit<T>(_ change: (Community) throws -> T) async throws -> T {
        guard let server else { throw CommunityError.unavailable }
        let draft = Community()
        draft.archive = archive
        let result = try change(draft)
        try await server.write(from: archive, to: draft.archive)
        return result
    }
    private let file: URL?

    var members: [Member] { archive.members }
    var posts: [Post] { archive.posts }
    var current: Member? { members.first { $0.id == archive.activeID } }
    var saved: Set<UUID> { current.flatMap { archive.bookmarks[$0.id] } ?? [] }
    var social: SocialData { archive.social ?? SocialData() }

    func updateSocial(_ change: (inout SocialData) -> Void) throws {
        var next = social
        change(&next)
        try update { $0.social = next }
    }

    init() { file = nil }

    init(file: URL) throws {
        self.file = file
        do {
            archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            archive = Archive()
        }
    }

    private func update(_ change: (inout Archive) -> Void) throws {
        var next = archive
        change(&next)
        if let file {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
            } catch {
                throw CommunityError.write
            }
        }
        archive = next
    }

    func select(_ member: Member) throws {
        guard members.contains(where: { $0.id == member.id }) else { throw CommunityError.unavailable }
        try update { $0.activeID = member.id }
    }

    func save(_ input: Member) throws {
        var member = input
        member.nickname = member.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        member.email = member.email.trimmingCharacters(in: .whitespacesAndNewlines)
        member.company = member.company.trimmingCharacters(in: .whitespacesAndNewlines)
        member.role = member.role.trimmingCharacters(in: .whitespacesAndNewlines)
        member.bio = member.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !member.nickname.isEmpty, (1...999).contains(member.cohort) else { throw CommunityError.invalidProfile }
        guard member.nickname.unicodeScalars.count <= 40, member.role.unicodeScalars.count <= 80,
              member.company.unicodeScalars.count <= 100, member.bio.unicodeScalars.count <= 1000
        else { throw CommunityError.profileLimit }
        guard member.email.utf8.count <= 254, member.email.isEmpty || member.contactURL != nil else { throw CommunityError.invalidEmail }
        guard !members.contains(where: {
            $0.id != member.id && $0.cohort == member.cohort &&
            $0.nickname.localizedCaseInsensitiveCompare(member.nickname) == .orderedSame
        }) else { throw CommunityError.duplicate }
        let index = members.firstIndex { $0.id == member.id }
        guard index == nil || current?.id == member.id else { throw CommunityError.unavailable }
        try update {
            if let index { $0.members[index] = member } else { $0.members.append(member) }
            $0.activeID = member.id
        }
    }

    func save(_ input: Post) throws {
        var post = input
        guard post.authorID == current?.id else { throw CommunityError.unavailable }
        post.title = post.title.trimmingCharacters(in: .whitespacesAndNewlines)
        post.body = post.body.trimmingCharacters(in: .whitespacesAndNewlines)
        post.link = post.link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !post.title.isEmpty, !post.body.isEmpty else { throw CommunityError.incomplete }
        guard post.link.isEmpty || post.url != nil else { throw CommunityError.invalidLink }
        if !post.topic.supportsDeadline { post.deadline = nil }
        let index = posts.firstIndex { $0.id == post.id }
        if let index, posts[index].authorID != post.authorID { throw CommunityError.unavailable }
        try update {
            if let index { $0.posts[index] = post } else { $0.posts.insert(post, at: 0) }
        }
    }

    func remove(_ post: Post) throws {
        guard posts.contains(where: { $0.id == post.id && $0.authorID == current?.id }) else {
            throw CommunityError.unavailable
        }
        try update { data in
            data.posts.removeAll { $0.id == post.id }
            data.social?.comments.removeAll { $0.postID == post.id }
            data.social?.likes.removeAll { $0.postID == post.id }
            for key in data.bookmarks.keys { data.bookmarks[key]?.remove(post.id) }
        }
    }

    func toggleBookmark(_ id: UUID) throws {
        guard let member = current, posts.contains(where: { $0.id == id }) else {
            throw CommunityError.unavailable
        }
        try update {
            if !$0.bookmarks[member.id, default: []].insert(id).inserted {
                $0.bookmarks[member.id]?.remove(id)
            }
        }
    }

    func results(topic: Topic?, query: String, savedOnly: Bool, openOnly: Bool, now: Date) -> [Post] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let ids = saved
        var names: [UUID: String] = [:]
        for member in members { names[member.id] = member.nickname }
        return posts.filter { post in
            (!savedOnly || ids.contains(post.id)) &&
            (topic == nil || topic == post.topic) &&
            (!openOnly || (post.topic.supportsDeadline && !post.expired(on: now))) &&
            (term.isEmpty || [post.title, post.body, names[post.authorID] ?? ""].contains {
                $0.localizedStandardContains(term)
            })
        }
    }
}
