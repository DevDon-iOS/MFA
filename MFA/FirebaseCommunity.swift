//
//  FirebaseCommunity.swift
//  MFA
//
//  Created by 이돈혁 on 12/15/26.
//

import CryptoKit
import FirebaseAuth
import FirebaseFirestore
import Foundation
import Observation

enum ServerError: String, LocalizedError {
    case invalidInvite = "초대 코드를 확인해 주세요."
    case invalidLogin = "이메일과 비밀번호를 확인해 주세요."
    case registration = "가입할 수 없습니다. 이메일과 비밀번호를 확인하거나 기존 계정으로 로그인해 주세요."
    case network = "서버에 연결할 수 없습니다. 네트워크를 확인해 주세요."
    case denied = "변경을 저장할 수 없습니다. 권한과 입력 내용을 확인해 주세요."
    case busy = "이전 변경을 저장 중입니다."
    case profile = "프로필을 불러올 수 없습니다."

    var errorDescription: String? { rawValue }
}

private struct Preferences: Codable, Equatable {
    var saved: Set<UUID> = []
    var lastVisit: Date?
}

@MainActor @Observable
final class FirebaseCommunity {
    enum Phase { case loading, login, registration, ready, failed }

    private(set) var phase: Phase = .loading
    private(set) var community = Community()
    private(set) var saving = false
    private(set) var offline = false
    private var uid = ""
    private let db = Firestore.firestore()
    private var listeners: [ListenerRegistration] = []
    private var generation = UUID()
    private var loading = Set<String>()
    private var cached = Set<String>()
    private var rawComments: [Comment] = []
    private var rawLikes: [Like] = []

    private var account: DocumentReference { db.collection("accounts").document(uid) }
    private var preferences: DocumentReference { account.collection("private").document("preferences") }

    func login(email: String, password: String, create: Bool) async throws {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if create {
                try await Auth.auth().createUser(withEmail: address, password: password)
            } else {
                try await Auth.auth().signIn(withEmail: address, password: password)
            }
        } catch {
            if (error as NSError).code == AuthErrorCode.networkError.rawValue { throw ServerError.network }
            throw create ? ServerError.registration : ServerError.invalidLogin
        }
        await start()
    }

    func logout() throws {
        guard !saving else { throw ServerError.busy }
        try Auth.auth().signOut()
        reset()
        phase = .login
    }

    private func reset() {
        generation = UUID()
        listeners.forEach { $0.remove() }
        listeners.removeAll()
        uid = ""
        rawComments = []
        rawLikes = []
        cached = []
        offline = false
        community = Community()
    }

    func start() async {
        reset()
        guard let user = Auth.auth().currentUser else { phase = .login; return }
        uid = user.uid
        phase = .loading
        let session = generation
        do {
            let document = try await account.getDocument(source: .server)
            guard generation == session else { return }
            guard document.exists else { phase = .registration; return }
            guard let value = document.get("id") as? String, let id = UUID(uuidString: value) else {
                throw ServerError.profile
            }
            community.archive.activeID = id
            community.archive.social = SocialData()
            community.server = self
            listen(id)
        } catch {
            if generation == session { phase = .failed }
        }
    }

    func register(_ member: Member, code: String) async throws {
        guard phase == .registration, !saving else { throw ServerError.busy }
        saving = true
        defer { saving = false }
        let validation = Community()
        try validation.save(member)
        guard let profile = validation.current else { throw ServerError.profile }
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let digest = SHA256.hash(data: Data(normalized.utf8)).map { String(format: "%02x", $0) }.joined()
        let batch = db.batch()
        batch.setData(["id": profile.id.uuidString, "invite": digest], forDocument: account)
        try batch.setData(from: profile, forDocument: db.collection("members").document(profile.id.uuidString))
        do { try await batch.commit() }
        catch {
            if (error as NSError).code == FirestoreErrorCode.permissionDenied.rawValue {
                throw ServerError.invalidInvite
            }
            throw ServerError.network
        }
        await start()
    }

    private func listen(_ id: UUID) {
        loading = ["members", "posts", "comments", "likes", "requester", "recipient", "preferences"]
        watch("members", db.collection("members")) { store, rows in
            store.community.archive.members = try rows.map { try $0.data(as: Member.self) }
        }
        watch("posts", db.collection("posts")) { store, rows in
            store.community.archive.posts = try rows.map { try $0.data(as: Post.self) }
                .sorted { $0.createdAt > $1.createdAt }
            store.filterReactions()
        }
        watch("comments", db.collection("comments")) { store, rows in
            store.rawComments = try rows.map { try $0.data(as: Comment.self) }.sorted { $0.createdAt < $1.createdAt }
            store.filterReactions()
        }
        watch("likes", db.collection("likes")) { store, rows in
            store.rawLikes = try rows.map { try $0.data(as: Like.self) }
            store.filterReactions()
        }
        for key in ["requester", "recipient"] {
            watch(key, db.collection("connections").whereField(key, isEqualTo: id.uuidString)) { store, rows in
                let items = try rows.map { try $0.data(as: Connection.self) }
                store.community.archive.social?.connections.removeAll {
                    key == "requester" ? $0.requester == id : $0.recipient == id
                }
                store.community.archive.social?.connections.append(contentsOf: items)
            }
        }
        watch("preferences", account.collection("private")) { store, rows in
            let value = try rows.first?.data(as: Preferences.self) ?? Preferences()
            store.community.archive.bookmarks[id] = value.saved
            store.community.archive.social?.lastVisit[id] = value.lastVisit
        }
    }

    private func filterReactions() {
        let posts = Set(community.posts.map(\.id))
        let roots = Set(rawComments.filter { $0.parentID == nil }.map(\.id))
        community.archive.social?.comments = rawComments.filter {
            posts.contains($0.postID) && ($0.parentID.map(roots.contains) ?? true)
        }
        community.archive.social?.likes = rawLikes.filter { posts.contains($0.postID) }
    }

    private func watch(_ key: String, _ query: Query,
                       apply: @escaping @MainActor (FirebaseCommunity, [QueryDocumentSnapshot]) throws -> Void) {
        let session = generation
        let listener = query.addSnapshotListener(includeMetadataChanges: true) { [weak self] result, _ in
            Task { @MainActor in
                guard let self, self.generation == session else { return }
                do {
                    guard let result else { throw ServerError.network }
                    if result.metadata.isFromCache { self.cached.insert(key) } else { self.cached.remove(key) }
                    self.offline = !self.cached.isEmpty
                    if result.metadata.isFromCache && self.loading.contains(key) { return }
                    try apply(self, result.documents)
                    self.loading.remove(key)
                    if self.loading.isEmpty {
                        self.phase = self.community.current == nil ? .failed : .ready
                    }
                } catch {
                    self.reset()
                    self.phase = .failed
                }
            }
        }
        listeners.append(listener)
    }

    func write(from old: Community.Archive, to new: Community.Archive) async throws {
        guard !saving else { throw ServerError.busy }
        guard !offline else { throw ServerError.network }
        guard phase == .ready, let id = old.activeID, new.activeID == id,
              let before = old.social, let after = new.social else { throw CommunityError.unavailable }
        saving = true
        defer { saving = false }
        let batch = db.batch()
        func sync<T: Encodable & Equatable & Identifiable>(_ path: String, _ previous: [T], _ next: [T],
                                                          key: (T) -> String) throws where T.ID == UUID {
            let documents = db.collection(path)
            let existing = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let remaining = Set(next.map(\.id))
            for row in previous where !remaining.contains(row.id) {
                batch.deleteDocument(documents.document(key(row)))
            }
            for row in next where existing[row.id] != row {
                try batch.setData(from: row, forDocument: documents.document(key(row)))
            }
        }
        try sync("members", old.members, new.members) { $0.id.uuidString }
        try sync("posts", old.posts, new.posts) { $0.id.uuidString }
        try sync("connections", before.connections, after.connections) { "\($0.requester)_\($0.recipient)" }
        try sync("comments", before.comments, after.comments) { $0.id.uuidString }
        try sync("likes", before.likes, after.likes) { "\($0.postID)_\($0.authorID)" }
        let prefs = Preferences(saved: new.bookmarks[id] ?? [], lastVisit: after.lastVisit[id])
        if old.bookmarks[id] != new.bookmarks[id] || before.lastVisit[id] != after.lastVisit[id] {
            try batch.setData(from: prefs, forDocument: preferences)
        }
        do { try await batch.commit() }
        catch { throw ServerError.denied }
    }
}
