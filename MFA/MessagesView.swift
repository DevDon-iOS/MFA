//
//  MessagesView.swift
//  MFA
//
//  Created by 이돈혁 on 12/15/26.
//

import SwiftUI

struct MessagesView: View {
    @Environment(Community.self) private var community
    @State private var picking = false
    @State private var recipient: UUID?

    var body: some View {
        let threads = community.threads
        let friends = community.members.filter { community.friendship(with: $0.id) == .friends }
        NavigationStack {
            List(threads) { member in
                NavigationLink {
                    ConversationView(memberID: member.id)
                } label: {
                    thread(member)
                }
                .accessibilityIdentifier("thread-\(member.nickname)")
            }
            .listStyle(.plain)
            .overlay {
                if threads.isEmpty {
                    ContentUnavailableView {
                        Label("대화가 없습니다", systemImage: "bubble.left.and.bubble.right")
                    } description: {
                        if friends.isEmpty { Text("동문록에서 친구를 추가하면 대화할 수 있습니다.") }
                    } actions: {
                        if !friends.isEmpty {
                            Button("새 대화") { picking = true }
                                .accessibilityIdentifier("newMessage")
                        }
                    }
                }
            }
            .navigationTitle("대화")
            .toolbar {
                if !threads.isEmpty && !friends.isEmpty {
                    Button("새 대화", systemImage: "square.and.pencil") { picking = true }
                        .accessibilityIdentifier("newMessage")
                }
            }
            .sheet(isPresented: $picking) {
                RecipientPicker(friends: friends) { id in
                    picking = false
                    recipient = id
                }
            }
            .navigationDestination(item: $recipient) { ConversationView(memberID: $0) }
        }
    }

    private func thread(_ member: Member) -> some View {
        let unread = community.unreadCount(from: member.id)
        let last = community.messages(with: member.id).last
        return HStack(spacing: 12) {
            MemberAvatar(member: member, size: 48)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("\(member.nickname) · \(member.cohort)기").font(.headline)
                    Spacer()
                    if let last {
                        Text(last.createdAt, style: Calendar.current.isDateInToday(last.createdAt) ? .time : .date)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if let last {
                    HStack {
                        Text(last.body)
                            .font(.subheadline)
                            .foregroundStyle(unread > 0 ? .primary : .secondary)
                            .lineLimit(2)
                        Spacer()
                        if unread > 0 {
                            Text("\(unread)")
                                .font(.caption.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .foregroundStyle(.white)
                                .background(.blue, in: Capsule())
                                .accessibilityLabel("읽지 않은 메시지 \(unread)개")
                        }
                    }
                }
            }
        }
        .padding(.vertical, 5)
    }
}

private struct RecipientPicker: View {
    let friends: [Member]
    let select: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let matches = friends.filter {
            search.isEmpty || "\($0.nickname) \($0.cohort)기".localizedStandardContains(search)
        }
        NavigationStack {
            List(matches) { member in
                Button {
                    select(member.id)
                } label: {
                    HStack {
                        MemberAvatar(member: member, size: 40)
                        Text("\(member.nickname) · \(member.cohort)기")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recipient-\(member.nickname)")
            }
            .overlay {
                if matches.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .navigationTitle("새 대화")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "친구 검색")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
            }
        }
    }
}

struct ConversationView: View {
    let memberID: UUID
    @Environment(Community.self) private var community
    @State private var draft = ""
    @State private var errorMessage: String?

    var body: some View {
        if let member = community.members.first(where: { $0.id == memberID }) {
            let messages = community.messages(with: memberID)
            let friends = community.friendship(with: memberID) == .friends
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages, id: \.id) { message in
                            bubble(message, member: member)
                        }
                    }
                    .padding()
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.last?.id) {
                    if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            .overlay {
                if messages.isEmpty {
                    ContentUnavailableView("아직 메시지가 없습니다", systemImage: "bubble.left")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if friends {
                    composer
                } else {
                    Text("친구에게만 메시지를 보낼 수 있습니다.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
            .navigationTitle("\(member.nickname) · \(member.cohort)기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                NavigationLink {
                    MemberView(memberID: memberID)
                } label: {
                    MemberAvatar(member: member, size: 32)
                }
                .accessibilityLabel("동문 프로필")
                .accessibilityIdentifier("chatProfile")
            }
            .onAppear {
                guard community.unreadCount(from: memberID) > 0 else { return }
                do { try community.markRead(from: memberID) }
                catch { errorMessage = error.localizedDescription }
            }
            .communityError($errorMessage)
        } else {
            ContentUnavailableView("동문을 찾을 수 없습니다", systemImage: "person")
        }
    }

    private func bubble(_ message: DirectMessage, member: Member) -> some View {
        let mine = message.senderID == community.current?.id
        return VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
            Text(message.body)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(mine ? Color.white : .primary)
                .background(mine ? Color.blue : Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 18))
                .accessibilityLabel("\(mine ? "나" : member.nickname), \(message.body)")
            HStack(spacing: 6) {
                if mine && message.isRead { Text("읽음") }
                Text(message.createdAt, format: .dateTime.month().day().hour().minute())
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(mine ? .leading : .trailing, 40)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    private var composer: some View {
        HStack(alignment: .bottom) {
            TextField("메시지", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
                .accessibilityIdentifier("messageBody")
            Button {
                do {
                    try community.send(draft, to: memberID)
                    draft = ""
                } catch { errorMessage = error.localizedDescription }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("보내기")
            .accessibilityIdentifier("sendMessage")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

#Preview("메시지") {
    MessagesView().environment(Community())
}
