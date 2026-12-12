import SwiftUI

/// Temporada, estadísticas totales, ajustes de control y retos por código.
struct ProfileView: View {
    @EnvironmentObject private var store: GameStore
    @AppStorage("salida.swipe") private var swipe = 22.0
    @AppStorage("salida.buttons") private var buttons = false
    @AppStorage("salida.ghost") private var ghost = false
    @State private var code = ""
    @State private var codeError = false
    @State private var reward: Int?

    let onBack: () -> Void
    let onChallenge: (Challenge) -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 16) {
                    seasonCard
                    statsCard
                    controlsCard
                    challengeCard
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .alert("Premio de temporada", isPresented: Binding(
            get: { reward != nil },
            set: { if !$0 { reward = nil } }
        )) {
            Button("Genial") { reward = nil }
        } message: {
            Text("+\(reward ?? 0) monedas.")
        }
    }

    // MARK: Cabecera

    private var header: some View {
        HStack {
            Button(action: onBack) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                    Text("Menú").font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(Theme.panel.color))
            }
            .buttonStyle(.plain)
            Spacer()
            Text("Perfil")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
            CoinPill(coins: store.data.coins)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: Temporada

    private var seasonCard: some View {
        let xp = store.seasonXP
        let reached = store.seasonReached
        let claimed = store.seasonClaimed
        let next = min(Season.tiers - 1, reached)
        let previousTotal = next == 0 ? 0 : Season.cumulative(next - 1)
        let nextTotal = Season.cumulative(next)
        let fraction = reached >= Season.tiers ? 1.0
            : Double(xp - previousTotal) / Double(max(1, nextTotal - previousTotal))

        return card("Temporada · \(Season.title())", symbol: "calendar.badge.clock") {
            HStack {
                Text("\(xp) puntos de temporada")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("Escalón \(min(reached + 1, Season.tiers))/\(Season.tiers)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.amber.color)
            }
            Capsule()
                .fill(.white.opacity(0.14))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.amber.color)
                            .frame(width: geo.size.width * max(0.02, min(1, fraction)))
                    }
                }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(0..<Season.tiers, id: \.self) { tier in
                    let done = tier < claimed
                    let ready = tier < reached && !done
                    VStack(spacing: 2) {
                        Image(systemName: done ? "checkmark.circle.fill" : (ready ? "gift.fill" : "lock.fill"))
                            .font(.system(size: 15, weight: .bold))
                        Text("+\(Season.reward(tier))")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(done ? Theme.sign.shade(1.7).color : (ready ? Theme.bg.color : Color.white.opacity(0.4)))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(ready ? Theme.amber.color : Theme.panelLight.color))
                }
            }

            if claimed < reached {
                PillButton(title: "Reclamar +\(Season.reward(claimed))", icon: "gift.fill") {
                    reward = store.claimSeasonTier()
                }
            }
        }
    }

    // MARK: Estadísticas

    private var statsCard: some View {
        let d = store.data
        let km = Double(d.totalMeters ?? 0) / 1000
        let items: [(String, String, String)] = [
            ("flag.checkered", "Partidas", "\(d.runs)"),
            ("arrow.up.right", "Salidas", "\(d.exits)"),
            ("bolt.fill", "Cuasi-choques", "\(d.nearMisses)"),
            ("road.lanes", "Distancia", String(format: "%.1f km", km)),
            ("eurosign.circle.fill", "Monedas ganadas", "\(d.totalCoins ?? 0)"),
            ("flame.circle.fill", "Mejor combo", "x\(d.bestCombo ?? 0)"),
            ("truck.box.fill", "Jefes superados", "\(d.bosses ?? 0)"),
            ("star.fill", "Récord libre", "\(d.best)"),
            ("person.2.fill", "Retos ganados", "\(d.challengesWon ?? 0)")
        ]
        return card("Estadísticas", symbol: "chart.bar.fill") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 10) {
                        Image(systemName: item.0)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.sign.shade(1.7).color)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.2)
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Text(item.1)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelLight.color))
                }
            }
        }
    }

    // MARK: Controles

    private var controlsCard: some View {
        card("Controles", symbol: "hand.draw.fill") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Sensibilidad del gesto")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Text(swipe < 18 ? "Alta" : (swipe > 30 ? "Baja" : "Media"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.amber.color)
                }
                Slider(value: $swipe, in: 10...50, step: 2)
                    .tint(Theme.amber.color)
                    .accessibilityLabel("Sensibilidad del gesto")
                Text("Cuanto más a la izquierda, antes responde el deslizamiento.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Toggle(isOn: $buttons) {
                Text("Botones en pantalla")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .tint(Theme.sign.shade(1.7).color)
            Toggle(isOn: $ghost) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Coche fantasma en la ruta diaria")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text("Muestra translúcido tu mejor intento de hoy.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .tint(Theme.sign.shade(1.7).color)
        }
    }

    // MARK: Retos

    private var challengeCard: some View {
        let todayCode = Challenge(seed: DailyRoute.seed(), target: max(1, store.dailyBestToday)).code
        return card("Retos con código", symbol: "person.2.fill") {
            Text("Pega el código que te haya mandado alguien para jugar su misma ruta e intentar superar su puntuación.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            TextField("SALIDA-XXXX-0000", text: $code)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panelLight.color))
                #if os(iOS)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                #endif
            if codeError {
                Text("Ese código no es válido.")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.danger.color)
            }
            PillButton(title: "Jugar reto", icon: "flag.fill") {
                if let challenge = Challenge.parse(code) {
                    codeError = false
                    onChallenge(challenge)
                } else {
                    codeError = true
                }
            }
            if store.dailyBestToday > 0 {
                ShareLink(item: "Te reto en la ruta de hoy de Salida. Supera mis \(store.dailyBestToday) puntos: \(todayCode)") {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Retar con mi ruta de hoy")
                    }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.panelLight.color))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Utilidades

    private func card<Content: View>(_ title: String, symbol: String,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.5)
                    .textCase(.uppercase)
            }
            .foregroundStyle(.white.opacity(0.6))
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panel.color))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
    }
}
