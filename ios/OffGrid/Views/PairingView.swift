import CoreImage.CIFilterBuiltins
import SwiftUI

struct PairingView: View {
    @EnvironmentObject private var app: AppState

    @State private var name: String = ""
    @State private var seedBase64: String = ""
    @State private var isScannerPresented = false

    private let context = CIContext()
    private let qrFilter = CIFilter.qrCodeGenerator()

    private var pairingPayload: String {
        app.makePairingPayload(name: name, seedBase64: seedBase64) ?? ""
    }

    private var qrImage: Image? {
        guard !pairingPayload.isEmpty else { return nil }
        qrFilter.message = Data(pairingPayload.utf8)
        guard let outputImage = qrFilter.outputImage else { return nil }

        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return Image(decorative: cgImage, scale: 1.0)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        TerminalSectionHeader(title: "Pair in person", icon: "person.2.wave.2.fill")

                        TextField("Display name", text: $name)
                            .textInputAutocapitalization(.words)
                            .font(.system(.body, design: .rounded))
                            .fieldInput()

                        SecureField("Pairing seed", text: $seedBase64)
                            .font(.system(.callout, design: .rounded))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .fieldInput()

                        HStack(spacing: 10) {
                            Button {
                                seedBase64 = app.generateSeedBase64()
                                app.rememberGeneratedPairing(seedBase64: seedBase64)
                            } label: {
                                Label("Generate QR", systemImage: "qrcode")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: false))

                            Button {
                                app.addContact(name: name, pairingSeedBase64: seedBase64)
                            } label: {
                                Label("Save", systemImage: "checkmark")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: true))
                            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || seedBase64.isEmpty)
                        }
                    }
                }

                GlassCard {
                    VStack(spacing: 14) {
                        HStack {
                            TerminalSectionHeader(title: "QR code", icon: "qrcode.viewfinder")
                            Spacer()
                            Button {
                                isScannerPresented = true
                            } label: {
                                Label("Scan", systemImage: "camera.viewfinder")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: false))
                        }

                        if let qrImage {
                            qrImage
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 222, height: 222)
                                .padding(12)
                                .background(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                            VStack(spacing: 3) {
                                Text("Show this code to the peer device.")
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .foregroundStyle(Color.offgridText)

                                Text("The seed stays inside this QR and local Keychain.")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Color.offgridMuted)

                                Text("Relay ID \(app.myRelayID.prefix(8))...")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Color.offgridMuted)
                            }
                            .multilineTextAlignment(.center)
                        } else {
                            EmptyStateView(
                                icon: "qrcode",
                                title: "Ready to pair",
                                subtitle: "Enter your display name and generate a QR, or scan a peer's QR."
                            )
                            .frame(minHeight: 220)
                        }
                    }
                }

                #if DEBUG
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Simulator pairing", icon: "person.2.fill")

                        Text("Use Alice on one simulator and Bob on another to create a shared test pairing.")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Color.offgridMuted)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 10) {
                            Button {
                                app.configureSimulatorPairing(as: .alice)
                            } label: {
                                Label("Use Alice", systemImage: "a.circle.fill")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: false))

                            Button {
                                app.configureSimulatorPairing(as: .bob)
                            } label: {
                                Label("Use Bob", systemImage: "b.circle.fill")
                            }
                            .buttonStyle(FieldButtonStyle(prominent: true))
                        }

                        Text("Current relay ID \(app.myRelayID)")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Color.offgridMuted)
                            .lineLimit(1)
                    }
                }
                #endif

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TerminalSectionHeader(title: "Relay", icon: "network")

                        TextField("http://127.0.0.1:8001", text: $app.relayURLText)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .font(.system(.callout, design: .rounded))
                            .fieldInput()

                        TerminalStatusText(text: app.statusText, level: app.statusLevel)

                        Text("Fingerprint \(app.selectedFingerprint)")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Color.offgridMuted)
                            .lineLimit(1)
                    }
                }
            }
            .terminalScreenPadding()
        }
        .background(Color.offgridBackground)
        .scrollContentBackground(.hidden)
        .sheet(isPresented: $isScannerPresented) {
            NavigationStack {
                QRScannerView { code in
                    app.applyScannedPayload(code)
                    if let data = code.data(using: .utf8),
                       let payload = try? JSONDecoder().decode(AppState.PairingPayload.self, from: data) {
                        name = payload.name
                        seedBase64 = payload.seed
                    }
                    isScannerPresented = false
                }
                .ignoresSafeArea()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close") {
                            isScannerPresented = false
                        }
                    }
                }
                .toolbarBackground(Color.offgridBackground, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
            }
        }
    }
}
