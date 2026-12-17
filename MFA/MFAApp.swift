//
//  MFAApp.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import FirebaseCore
import FirebaseFirestore
import SwiftUI

@main
struct MFAApp: App {
    @State private var server: FirebaseCommunity

    init() {
        FirebaseApp.configure()
        let settings = FirestoreSettings()
        settings.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = settings
        _server = State(initialValue: FirebaseCommunity())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(server)
                .task { await server.start() }
        }
    }
}

private struct RootView: View {
    @Environment(FirebaseCommunity.self) private var server
    @State private var error: String?

    var body: some View {
        Group {
            switch server.phase {
            case .loading:
                ProgressView("불러오는 중")
            case .failed:
                ContentUnavailableView {
                    Label("데이터를 불러올 수 없습니다", systemImage: "wifi.exclamationmark")
                } actions: {
                    Button("다시 시도") { Task { await server.start() } }
                    Button("로그아웃") {
                        do { try server.logout() } catch { self.error = error.localizedDescription }
                    }
                }
            case .login:
                AccountView()
            case .registration:
                MemberEditor(member: Member(), registering: true)
            case .ready:
                CommunityView()
                    .id(server.community.current?.id)
                    .safeAreaInset(edge: .top) {
                        if server.offline {
                            Text("오프라인 · 연결을 기다리는 중").font(.footnote)
                        } else if server.saving {
                            ProgressView().controlSize(.small)
                        }
                    }
            }
        }
        .environment(server.community)
        .communityError($error)
    }
}

private struct CommunityView: View {
    @Environment(Community.self) private var community

    var body: some View {
        TabView {
            Tab("게시판", systemImage: "rectangle.stack") { BoardView(savedOnly: false) }
            Tab("동문록", systemImage: "person.2") { DirectoryView() }
                .badge(community.incomingCount)
            Tab("활동", systemImage: "bell") { ActivityView() }
                .badge(community.unreadActivities)
            Tab("내 프로필", systemImage: "person.crop.circle") { MyProfileView() }
        }
    }
}
