import SwiftUI

struct MenuView: View {
    @EnvironmentObject private var store: GameStore
    @AppStorage("salida.view3d") private var view3D = true
    let onPlay: (GameMode) -> Void
    let onGarage: () -> Void

    var body: some View {
        ZStack {
            RoadBackdrop().ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer(minLength: 16)
                titleSign
                Spacer(minLength: 8)

                VStack(spacing: 12) {
                    MenuButton(
                        title: "Ruta diaria",
                        subtitle: "\(DailyRoute.title()) · récord \(store.dailyBestToday)",
                        icon: "calendar",
                        primary: true
                    ) { onPlay(.daily) }

                    MenuButton(
                        title: "Partida libre",
                        subtitle: "Récord \(store.data.best)",
                        icon: "infinity"
                    ) { onPlay(.free) }

                    MenuButton(
                        title: "Garaje",
                        subtitle: "\(store.data.coins) monedas · \(store.selectedCar.name)",
                        icon: "car.2.fill"
                    ) { onGarage() }

                    MenuButton(
                        title: "Clasificación",
                        subtitle: "Game Center",
                        icon: "trophy.fill"
                    ) { GameCenterManager.shared.showLeaderboards() }
                }
                .frame(maxWidth: 440)

                HStack(spacing: 14) {
                    IconToggle(
                        onIcon: "view.3d",
                        offIcon: "view.2d",
                        isOn: view3D
                    ) { view3D.toggle() }

                    IconToggle(
                        onIcon: "speaker.wave.2.fill",
                        offIcon: "speaker.slash.fill",
                        isOn: store.data.sound
                    ) { store.setSound(!store.data.sound) }

                    #if os(iOS)
                    IconToggle(
                        onIcon: "iphone.radiowaves.left.and.right",
                        offIcon: "iphone.slash",
                        isOn: store.data.haptics
                    ) { store.setHaptics(!store.data.haptics) }
                    #endif
                }

                Spacer(minLength: 12)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private var titleSign: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text("SALIDA")
                    .font(.system(size: 46, weight: .black, design: .rounded))
                    .tracking(2)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 34, weight: .black))
            }
            Text("Autopista arcade")
                .font(.system(size: 13, weight: .semibold))
                .tracking(3)
                .textCase(.uppercase)
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.sign.color))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white, lineWidth: 4)
                .padding(5)
        )
        .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
    }
}
