import SwiftUI

struct ChatView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if app.contacts.isEmpty {
                    EmptyStateView(
                        icon: "person.crop.circle.badge.plus",
                        title: "No chats yet",
                        subtitle: "Pair in person with a QR code to start an encrypted chat."
                    )
                    .padding(.top, 36)
                } else {
                    ForEach(app.contacts) { contact in
                        NavigationLink {
                            ChatThreadView(contact: contact)
                                .navigationTitle(displayName(for: contact))
                                .navigationBarTitleDisplayMode(.inline)
                                .onAppear {
                                    app.selectedContactID = contact.id
                                }
                        } label: {
                            ConversationRow(
                                contact: contact,
                                messages: app.messagesByContact[contact.id] ?? [],
                                selected: app.selectedContactID == contact.id
                            )
                        }
                        .buttonStyle(.plain)

                        if contact.id != app.contacts.last?.id {
                            Divider()
                                .overlay(Color.offgridBorder.opacity(0.28))
                                .padding(.leading, 76)
                        }
                    }
                }
            }
            .padding(.top, 6)
        }
        .background(Color.offgridBackground)
        .scrollContentBackground(.hidden)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    PairingView()
                        .navigationTitle("Pair")
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    Image(systemName: "qrcode.viewfinder")
                        .accessibilityLabel("Pair")
                }
            }
        }
    }

    private func displayName(for contact: Contact) -> String {
        contact.name.hasPrefix("pending ") ? "Waiting for peer" : contact.name
    }
}

private struct ConversationRow: View {
    let contact: Contact
    let messages: [ChatMessage]
    let selected: Bool

    var body: some View {
        HStack(spacing: 13) {
            Circle()
                .fill(selected ? Color.offgridAccent : Color.offgridSurface2)
                .frame(width: 54, height: 54)
                .overlay {
                    Text(initial)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(selected ? Color.offgridBackground : Color.offgridAccent)
                }

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(displayName)
                        .font(.system(.headline, design: .rounded).weight(.semibold))
                        .foregroundStyle(Color.offgridText)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    if let lastMessage {
                        Text(lastMessage.timestamp, style: .time)
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Color.offgridMuted)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.offgridMuted)
                    Text(subtitle)
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Color.offgridMuted)
                        .lineLimit(1)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.offgridMuted.opacity(0.75))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var lastMessage: ChatMessage? {
        messages.last
    }

    private var subtitle: String {
        guard let lastMessage else {
            return contact.relayID.hasPrefix("pending:") ? "Waiting for first peer reply" : "Tap to start encrypted chat"
        }
        return lastMessage.isFromMe ? "You: \(lastMessage.text)" : lastMessage.text
    }

    private var initial: String {
        String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
    }

    private var displayName: String {
        contact.name.hasPrefix("pending ") ? "Waiting for peer" : contact.name
    }
}

private struct ChatThreadView: View {
    @EnvironmentObject private var app: AppState
    @State private var draft: String = ""

    let contact: Contact

    var body: some View {
        VStack(spacing: 0) {
            ChatHeader(contact: contact)
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 10)

            Divider()
                .overlay(Color.offgridBorder.opacity(0.35))

            ScrollView {
                LazyVStack(spacing: 10) {
                    let messages = app.messagesByContact[contact.id] ?? []
                    if messages.isEmpty {
                        EmptyStateView(
                            icon: "bubble.left.and.bubble.right",
                            title: "No messages",
                            subtitle: "Send a message after pairing."
                        )
                        .padding(.top, 36)
                    } else {
                        ForEach(messages) { message in
                            MessageBubble(message: message)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
            .background(Color.offgridBackground)

            ComposerBar(draft: $draft) {
                app.selectedContactID = contact.id
                let text = draft
                draft = ""
                Task {
                    await app.sendMessage(text: text)
                }
            }
        }
        .background(Color.offgridBackground)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    app.selectedContactID = contact.id
                    Task {
                        await app.refreshInbox()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .accessibilityLabel("Refresh Inbox")
                }
            }
        }
    }
}

private struct ChatHeader: View {
    @EnvironmentObject private var app: AppState
    let contact: Contact

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.offgridAccent)
                .frame(width: 44, height: 44)
                .overlay {
                    Text(initial)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(Color.offgridBackground)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(displayName)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Color.offgridText)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(app.statusText)
                        .lineLimit(1)
                }
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(app.statusLevel == .error ? Color.offgridDanger : Color.offgridMuted)
            }

            Spacer()
        }
    }

    private var initial: String {
        String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
    }

    private var displayName: String {
        contact.name.hasPrefix("pending ") ? "Waiting for peer" : contact.name
    }
}

private struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.isFromMe {
                Spacer(minLength: 42)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(message.text)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(message.isFromMe ? Color.offgridBackground : Color.offgridText)
                    .fixedSize(horizontal: false, vertical: true)

                Text(message.timestamp, style: .time)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(message.isFromMe ? Color.offgridBackground.opacity(0.65) : Color.offgridMuted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(message.isFromMe ? Color.offgridAccent : Color.offgridSurface2)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .frame(maxWidth: 295, alignment: message.isFromMe ? .trailing : .leading)

            if !message.isFromMe {
                Spacer(minLength: 42)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ComposerBar: View {
    @Binding var draft: String
    let send: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            TextField("Message", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .font(.system(.body, design: .rounded))
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color.offgridSurface2)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .foregroundStyle(Color.offgridText)

            Button(action: send) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.offgridBackground)
                    .frame(width: 42, height: 42)
                    .background(Color.offgridAccent)
                    .clipShape(Circle())
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.offgridSurface)
    }
}
