import SwiftUI

@main
struct ACCNativeApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .tint(Color(red: 0.12, green: 0.42, blue: 0.92))
                .onAppear {
                    if app.phase == .probing { app.start() }
                }
        }
    }
}
