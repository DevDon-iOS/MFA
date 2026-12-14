//
//  MFAApp.swift
//  MFA
//
//  Created by 이돈혁 on 12/14/26.
//

import SwiftUI

@main
struct MFAApp: App {
    @State private var community: Community?
    @State private var failed = false

    var body: some Scene {
        WindowGroup {
            if let community {
                CommunityView().environment(community)
            } else if failed {
                ContentUnavailableView {
                    Label("저장한 데이터를 열 수 없습니다", systemImage: "externaldrive.badge.exclamationmark")
                } actions: {
                    Button("다시 시도", action: load)
                }
            } else {
                ProgressView().task { load() }
            }
        }
    }

    private func load() {
        do {
            let file = URL.applicationSupportDirectory.appending(path: "community.json")
            community = try Community(file: file)
        } catch {
            failed = true
        }
    }
}

private struct CommunityView: View {
    @Environment(Community.self) private var community

    var body: some View {
        if community.current == nil {
            MemberEditor(member: Member())
        } else {
            TabView {
                Tab("게시판", systemImage: "rectangle.stack") { BoardView(savedOnly: false) }
                Tab("동문록", systemImage: "person.2") { DirectoryView() }
                    .badge(community.incomingCount)
                Tab("대화", systemImage: "bubble.left.and.bubble.right") { MessagesView() }
                    .badge(community.unreadCount())
                Tab("활동", systemImage: "bell") { ActivityView() }
                    .badge(community.unreadActivities)
                Tab("내 프로필", systemImage: "person.crop.circle") { MyProfileView() }
            }
            .id(community.current?.id)
        }
    }
}
