import SwiftUI

struct DebugView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Startup checks", icon: "lock.shield.fill")
                        TerminalStatusText(text: app.statusText, level: app.statusLevel)

                        Button {
                            Task {
                                await app.runStartupSecurityAudit()
                            }
                        } label: {
                            Label("Run checks", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(FieldButtonStyle(prominent: true))
                    }
                }

                if let audit = app.securityAudit {
                    VStack(spacing: 10) {
                        ForEach(audit.checks) { check in
                            SecurityCheckRow(check: check)
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Connection", icon: "network")
                        DetailLine(title: "Relay", value: app.relayURLText)
                        DetailLine(title: "Local ID", value: String(app.myRelayID.prefix(8)))
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Pairing", icon: "person.2.badge.key.fill")
                        DetailLine(title: "Selected", value: app.selectedContact?.name ?? "None")
                        DetailLine(title: "Peer ID", value: app.selectedContact.map { String($0.relayID.prefix(8)) } ?? "None")
                        DetailLine(title: "Fingerprint", value: app.selectedFingerprint)
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Tamper checks", icon: "checkmark.shield.fill")
                        Text("Runs local AES-GCM checks against modified message data.")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Color.offgridMuted)

                        Button {
                            app.runLocalTamperChecks()
                        } label: {
                            Label("Run tamper checks", systemImage: "bolt.shield")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(FieldButtonStyle(prominent: true))

                        if !app.tamperCheckResults.isEmpty {
                            VStack(spacing: 8) {
                                ForEach(app.tamperCheckResults) { result in
                                    TamperResultRow(result: result)
                                }
                            }
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Relay evidence", icon: "server.rack")
                        Text("Relay envelopes currently stored by the server.")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Color.offgridMuted)

                        Button {
                            Task {
                                await app.loadRelayEvidence()
                            }
                        } label: {
                            Label("Load relay envelopes", systemImage: "tray.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(FieldButtonStyle(prominent: false))

                        if app.relayEvidenceMessages.isEmpty {
                            Text("No relay envelopes loaded.")
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(Color.offgridMuted)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(app.relayEvidenceMessages, id: \.id) { message in
                                    RelayEnvelopeRow(message: message)
                                }
                            }
                        }
                    }
                }
            }
            .terminalScreenPadding()
        }
        .background(Color.offgridBackground)
        .scrollContentBackground(.hidden)
    }
}

private struct TamperResultRow: View {
    let result: TamperCheckResult

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .foregroundStyle(result.passed ? Color.offgridAccent : Color.offgridDanger)

            VStack(alignment: .leading, spacing: 3) {
                Text(result.title)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color.offgridText)

                Text(result.detail)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Color.offgridMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.offgridSurface2)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct RelayEnvelopeRow: View {
    let message: ServerMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            DetailLine(title: "ID", value: short(message.id))
            DetailLine(title: "From", value: short(message.from))
            DetailLine(title: "To", value: short(message.to))
            DetailLine(title: "Nonce", value: message.nonce)
            DetailLine(title: "Ciphertext", value: short(message.ciphertext, limit: 26))
            DetailLine(title: "Bytes", value: "\(ciphertextByteCount)")
        }
        .padding(10)
        .background(Color.offgridSurface2)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var ciphertextByteCount: Int {
        Data(base64Encoded: message.ciphertext)?.count ?? 0
    }

    private func short(_ value: String, limit: Int = 18) -> String {
        guard value.count > limit else {
            return value
        }
        return "\(value.prefix(limit))..."
    }
}

private struct DetailLine: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(Color.offgridMuted)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color.offgridText)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
    }
}
