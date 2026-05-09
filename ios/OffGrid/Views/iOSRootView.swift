import SwiftUI

enum AppTab: String, CaseIterable {
    case chat
    case pair
    case debug
}

/// Top-level view for iPhone. The app opens after startup checks unless
/// a critical device or relay issue is detected.
struct iOSRootView: View {
    @EnvironmentObject private var app: AppState
    @State private var selectedTab: AppTab = .chat
    @State private var checksComplete = false

    var body: some View {
        ZStack {
            if checksComplete {
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        ChatView()
                            .navigationTitle("Chats")
                            .appNavigationBar()
                    }
                    .tag(AppTab.chat)
                    .tabItem {
                        Label("Chats", systemImage: "bubble.left.and.bubble.right.fill")
                    }

                    NavigationStack {
                        PairingView()
                            .navigationTitle("Pair")
                            .appNavigationBar()
                    }
                    .tag(AppTab.pair)
                    .tabItem {
                        Label("Pair", systemImage: "qrcode.viewfinder")
                    }

                    NavigationStack {
                        DebugView()
                            .navigationTitle("Checks")
                            .appNavigationBar()
                    }
                    .tag(AppTab.debug)
                    .tabItem {
                        Label("Checks", systemImage: "lock.shield.fill")
                    }
                }
                .background(Color.offgridBackground)
                .toolbarBackground(Color.offgridBackground, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
                .transition(.opacity)
            } else {
                StartupLockView {
                    withAnimation(.easeOut(duration: 0.28)) {
                        checksComplete = true
                    }
                }
                .transition(.opacity)
            }
        }
        .tint(Color.offgridAccent)
        .onChange(of: app.relayURLText) { _ in
            app.isSecurityWarningPresented = false
        }
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(Color.offgridAccent)
            Text(title)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(Color.offgridText)
            Text(subtitle)
                .font(.system(.callout, design: .rounded))
                .foregroundStyle(Color.offgridMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .padding(20)
    }
}

struct SecurityCheckRow: View {
    let check: SecurityCheck

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(check.title)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color.offgridText)

                Text(check.detail)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Color.offgridMuted)

                Text(check.recommendation)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(color.opacity(0.9))
                    .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.offgridSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var color: Color {
        switch check.level {
        case .ok:
            return .offgridSuccess
        case .warning:
            return .offgridAccent
        case .critical:
            return .offgridDanger
        }
    }

    private var icon: String {
        switch check.level {
        case .ok:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.circle.fill"
        case .critical:
            return "xmark.octagon.fill"
        }
    }
}

private extension View {
    func appNavigationBar() -> some View {
        self
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.offgridBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
