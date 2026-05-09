import SwiftUI

/// macOS split-view layout (used by swift run on macOS).
/// iOS uses iOSRootView instead.
struct RootView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        NavigationView {
            List(app.contacts, selection: $app.selectedContactID) { contact in
                Text(contact.name)
                    .font(.system(.callout, design: .rounded))
                    .foregroundColor(.offgridText)
                    .tag(contact.id)
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .background(Color.offgridSurface)
            .navigationTitle("OffGrid")

            VStack(spacing: 0) {
                PairingView()
                    .padding(12)
                    .background(Color.offgridBackground)
                Divider()
                    .overlay(Color.offgridBorder)
                ChatView()
                    .padding(12)
            }
            .background(Color.offgridBackground)
            .navigationTitle(app.selectedContact?.name ?? "Messages")
        }
        .background(Color.offgridBackground)
        .tint(.offgridAccent)
    }
}
