import SwiftUI

struct MenuView: View {
    @EnvironmentObject private var store: GameStore
    @AppStorage("salida.view3d") private var view3D = true
    @AppStorage("salida.reduceFx") private var reduceFx = false
    @State private var chestReward: Int?
    let onPlay: (GameMode) -> Void
    let onGarage: () -> Void
    let onAchievements: () -> Void
    let onProfile: () -> Void

    var body: some View {
        ZStack {
            RoadBackdrop().ignoresSafeArea()

            ScrollView(showsIndicators: false) {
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

                    if store.chestAvailable {
                        MenuButton(
                            title: "Cofre diario",
                            subtitle: store.streak > 0 ? "Racha de \(store.streak) días" : "Empieza tu racha",
                            icon: "gift.fill"
                        ) {
                            chestReward = store.claimChest()
                            Reminders.offerDailyReminder()
                        }
                    }

                    MenuButton(
                        title: "Clasificación",
                        subtitle: "Game Center",
                        icon: "trophy.fill"
                    ) { GameCenterManager.shared.showLeaderboards() }
                }
                .frame(maxWidth: 440)

                MissionsCard(missions: store.data.missions ?? [])
                    .frame(maxWidth: 440)

                HStack(spacing: 10) {
                    IconToggle(
                        onIcon: "medal.fill",
                        offIcon: "medal.fill",
                        isOn: true
                    ) { onAchievements() }

                    IconToggle(
                        onIcon: "person.crop.circle.fill",
                        offIcon: "person.crop.circle.fill",
                        isOn: true
                    ) { onProfile() }

                    IconToggle(
                        onIcon: "sparkles",
                        offIcon: "sparkles",
                        isOn: !reduceFx
                    ) { reduceFx.toggle() }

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
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { store.refreshMissions() }
        .alert("Cofre diario", isPresented: Binding(
            get: { chestReward != nil },
            set: { if !$0 { chestReward = nil } }
        )) {
            Button("Genial") { chestReward = nil }
        } message: {
            Text("+\(chestReward ?? 0) monedas. Vuelve mañana para mantener la racha (\(store.streak) días).")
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


private struct MissionsCard: View {
    let missions: [Mission]

    var body: some View {
        if !missions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Misiones de hoy")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(2)
                    .textCase(.uppercase)
                    .foregroundStyle(.white.opacity(0.6))

                ForEach(missions) { mission in
                    HStack(spacing: 10) {
                        Image(systemName: mission.done ? "checkmark.circle.fill" : mission.kind.symbol)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(mission.done ? Theme.sign.shade(1.7).color : Color.white.opacity(0.75))
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(mission.kind.title(mission.target))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(mission.done ? 0.5 : 0.95))
                                .lineLimit(1)
                            Capsule()
                                .fill(.white.opacity(0.14))
                                .frame(height: 4)
                                .overlay(alignment: .leading) {
                                    GeometryReader { geo in
                                        Capsule()
                                            .fill(mission.done ? Theme.sign.shade(1.7).color : Theme.amber.color)
                                            .frame(width: geo.size.width * mission.fraction)
                                    }
                                }
                        }
                        Text("+\(mission.reward)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.amber.color)
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panel.color))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
        }
    }
}
