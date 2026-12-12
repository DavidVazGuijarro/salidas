import SwiftUI

struct ContentView: View {
    @StateObject private var store = GameStore()
    @State private var screen: Screen = .menu

    enum Screen: Equatable {
        case menu
        case garage
        case achievements
        case profile
        case play(GameMode, UUID)
    }

    var body: some View {
        ZStack {
            Theme.bg.color.ignoresSafeArea()

            switch screen {
            case .menu:
                MenuView(
                    onPlay: { mode in screen = .play(mode, UUID()) },
                    onGarage: { screen = .garage },
                    onAchievements: { screen = .achievements },
                    onProfile: { screen = .profile }
                )
                .transition(.opacity)
            case .garage:
                GarageView(onBack: { screen = .menu })
                    .transition(.opacity)
            case .achievements:
                AchievementsView(onBack: { screen = .menu })
                    .transition(.opacity)
            case .profile:
                ProfileView(
                    onBack: { screen = .menu },
                    onChallenge: { challenge in
                        store.pendingChallenge = challenge
                        screen = .play(.free, UUID())
                    }
                )
                .transition(.opacity)
            case .play(let mode, let id):
                GameView(
                    mode: mode,
                    store: store,
                    onExit: { screen = .menu },
                    onRetry: { screen = .play(mode, UUID()) }
                )
                .id(id)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: screen)
        .environmentObject(store)
        .preferredColorScheme(.dark)
        .onAppear {
            GameCenterManager.shared.authenticate()
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 640)
        #endif
    }
}
