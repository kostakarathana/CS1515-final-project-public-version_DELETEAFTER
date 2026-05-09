import SwiftUI

struct TerminalBackground: View {
    var body: some View {
        Color.offgridBackground
            .ignoresSafeArea()
    }
}

struct StartupLockView: View {
    let onComplete: () -> Void

    @EnvironmentObject private var app: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isChecking = true
    @State private var isLocked = false
    @State private var rotation = 0.0
    @State private var didStart = false

    var body: some View {
        ZStack {
            TerminalBackground()

            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(Color.offgridAccent.opacity(0.14))
                        .frame(width: 118, height: 118)

                    Image(systemName: isLocked ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 48, weight: .semibold))
                        .foregroundStyle(isBlocked ? Color.offgridDanger : Color.offgridAccent)
                        .rotationEffect(.degrees(isChecking && !reduceMotion ? rotation : 0))
                        .accessibilityHidden(true)
                }

                VStack(spacing: 8) {
                    Text(title)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(Color.offgridText)
                        .multilineTextAlignment(.center)

                    Text(subtitle)
                        .font(.system(.callout, design: .rounded))
                        .foregroundStyle(Color.offgridMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }

                if isChecking {
                    ProgressView()
                        .tint(Color.offgridAccent)
                        .accessibilityLabel("Running startup checks")
                } else if let audit = app.securityAudit, audit.hasCriticalIssues {
                    VStack(spacing: 10) {
                        ForEach(audit.criticalIssues.prefix(3)) { check in
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Color.offgridDanger)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(check.title)
                                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                        .foregroundStyle(Color.offgridText)
                                    Text(check.recommendation)
                                        .font(.system(.caption, design: .rounded))
                                        .foregroundStyle(Color.offgridMuted)
                                }
                                Spacer()
                            }
                            .padding(12)
                            .background(Color.offgridSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        HStack(spacing: 10) {
                            Button {
                                runChecks()
                            } label: {
                                Label("Rerun", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: false))

                            Button {
                                onComplete()
                            } label: {
                                Text("Open anyway")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: true))
                        }
                    }
                    .frame(maxWidth: 360)
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .onAppear {
            runChecks()
        }
    }

    private var isBlocked: Bool {
        app.securityAudit?.hasCriticalIssues == true
    }

    private var title: String {
        if isChecking {
            return "Checking OffGrid"
        }
        if isBlocked {
            return "Review Before Opening"
        }
        return "Secure Session Ready"
    }

    private var subtitle: String {
        if isChecking {
            return "Verifying relay, network, camera, protected data, and pairing state."
        }
        if let audit = app.securityAudit, audit.hasCriticalIssues {
            return audit.summary
        }
        return "No severe startup issues found."
    }

    private func runChecks() {
        guard !didStart || !isChecking else { return }
        didStart = true
        isChecking = true
        isLocked = false

        if !reduceMotion {
            rotation = 0
            withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) {
                rotation = 360
            }
        }

        Task {
            try? await Task.sleep(nanoseconds: reduceMotion ? 650_000_000 : 1_200_000_000)

            await app.runStartupSecurityAudit()

            await MainActor.run {
                isChecking = false
                rotation = 0

                guard app.securityAudit?.hasCriticalIssues != true else {
                    isLocked = false
                    return
                }

                withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                    isLocked = true
                }
            }

            guard await MainActor.run(body: { app.securityAudit?.hasCriticalIssues != true }) else {
                return
            }

            try? await Task.sleep(nanoseconds: reduceMotion ? 450_000_000 : 750_000_000)
            await MainActor.run {
                onComplete()
            }
        }
    }
}

struct GlassCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.offgridSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.offgridBorder.opacity(0.55), lineWidth: 1)
        }
    }
}

struct TerminalSectionHeader: View {
    let title: String
    let icon: String

    var body: some View {
        Label(title, systemImage: icon)
            .font(.system(.headline, design: .rounded).weight(.semibold))
            .foregroundStyle(Color.offgridText)
            .labelStyle(.titleAndIcon)
    }
}

struct TerminalStatusText: View {
    let text: String
    let level: AppState.StatusLevel

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(text)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color.offgridMuted)
        }
    }

    private var color: Color {
        switch level {
        case .neutral:
            return .offgridMuted
        case .success:
            return .offgridSuccess
        case .error:
            return .offgridDanger
        }
    }
}

struct FloatingTabButton: View {
    let title: String
    let icon: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Color.offgridAccent : Color.offgridMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .accessibilityValue(selected ? "Selected" : "")
    }
}

extension View {
    func terminalScreenPadding() -> some View {
        self
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 18)
    }
}
