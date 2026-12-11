import SwiftUI

@main
struct SalidaApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        #if os(macOS)
        .defaultSize(width: 520, height: 860)
        .windowResizability(.contentMinSize)
        #endif
    }
}
