import SwiftUI

@main
struct OffGridApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            iOSRootView()
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .tint(.offgridAccent)
        }
    }
}
