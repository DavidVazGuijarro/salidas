import SwiftUI
import SpriteKit

struct GameView: View {
    let mode: GameMode
    let onExit: () -> Void
    let onRetry: () -> Void

    @StateObject private var session: GameSession
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focused: Bool
    @AppStorage("salida.view3d") private var view3D = true
    @AppStorage("salida.buttons") private var buttons = false
    @AppStorage("salida.reduceFx") private var reduceFx = false

    init(mode: GameMode, store: GameStore, onExit: @escaping () -> Void, onRetry: @escaping () -> Void) {
        self.mode = mode
        self.onExit = onExit
        self.onRetry = onRetry
        _session = StateObject(wrappedValue: GameSession(mode: mode, store: store))
    }

    var body: some View {
        ZStack {
            if view3D {
                Game3DView(session: session)
                    .ignoresSafeArea()
            } else {
                SpriteView(scene: session.scene, isPaused: session.paused)
                    .ignoresSafeArea()
            }

            if let service = session.siren, session.result == nil, !session.paused {
                sirenAlert(service)
            }

            if session.weather == .rain && !reduceFx {
                RainDrops()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            hud
                .allowsHitTesting(false)

            if let step = session.tutorial, session.result == nil, !session.paused {
                tutorialBubble(step)
            }

            if buttons && session.result == nil && !session.paused {
                controlButtons
            }

            pauseButton

            if session.paused {
                pauseOverlay
            }
            if let result = session.result {
                ResultOverlay(result: result, onRetry: onRetry, onExit: onExit)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow, phases: .down) { _ in
            session.scene.requestMove(-1)
            return .handled
        }
        .onKeyPress(.rightArrow, phases: .down) { _ in
            session.scene.requestMove(1)
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "aA"), phases: .down) { _ in
            session.scene.requestMove(-1)
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "dD"), phases: .down) { _ in
            session.scene.requestMove(1)
            return .handled
        }
        .onKeyPress(.escape, phases: .down) { _ in
            session.togglePause()
            return .handled
        }
        .onKeyPress(.space, phases: .down) { _ in
            session.togglePause()
            return .handled
        }
        .onAppear { focused = true }
        .onDisappear { session.teardown() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { session.setPaused(true) }
        }
    }

    // MARK: HUD

    private var hud: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(session.score)")
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("\(session.speedKmh) km/h")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                HStack(spacing: 4) {
                    ForEach(0..<session.maxLives, id: \.self) { index in
                        Image(systemName: "car.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(index < session.lives ? Theme.sign.shade(1.7).color : Color.white.opacity(0.2))
                    }
                }
                .padding(.trailing, 54)
                .padding(.top, 6)
            }

            if !session.powers.isEmpty {
                powerRow
            }

            if session.combo > 0 {
                comboBadge
            }

            if let meters = session.exitDistance {
                exitChip(meters)
            }

            Spacer()
        }
        .shadow(color: .black.opacity(0.55), radius: 3)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .overlay(alignment: .top) {
            if let banner = session.banner {
                SignBanner(text: banner.text, kind: banner.kind)
                    .padding(.top, 150)
                    .transition(.scale.combined(with: .opacity))
                    .id(banner.id)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: session.banner)
    }

    private var powerRow: some View {
        HStack(spacing: 8) {
            ForEach(session.powers) { power in
                HStack(spacing: 6) {
                    Image(systemName: power.kind.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                    Capsule()
                        .fill(.white.opacity(0.2))
                        .frame(width: 34, height: 5)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white)
                                .frame(width: 34 * max(0.04, power.fraction), height: 5)
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(power.kind.color.color.opacity(0.85)))
            }
        }
    }

    private var comboBadge: some View {
        HStack(spacing: 10) {
            Text("x\(session.combo)")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(Theme.amber.color)
            Capsule()
                .fill(.white.opacity(0.15))
                .frame(width: 90, height: 6)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Theme.amber.color)
                        .frame(width: 90 * max(0, min(1, session.comboProgress)), height: 6)
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(.black.opacity(0.45)))
    }

    private func exitChip(_ meters: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 15, weight: .black))
            Text(meters > 0 ? "SALIDA · \(meters) m" : "SALIDA AHORA")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.sign.color))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white, lineWidth: 2).padding(2))
    }

    // MARK: Tutorial y controles

    /// Aviso de vehículo prioritario por detrás: destellos rojo y azul y su nombre.
    private func sirenAlert(_ service: Int) -> some View {
        let names = ["Ambulancia", "Policía", "Bomberos"]
        return TimelineView(.animation) { timeline in
            let on = Int(timeline.date.timeIntervalSinceReferenceDate * 3.5) % 2 == 0
            VStack {
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "light.beacon.max.fill")
                        .font(.system(size: 16, weight: .black))
                    Text("\(names[min(2, max(0, service))]) detrás: déjale paso")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(on ? Color(red: 0.85, green: 0.1, blue: 0.12) : Color(red: 0.12, green: 0.3, blue: 0.9)))
                .padding(.bottom, buttons ? 130 : 80)
            }
        }
        .allowsHitTesting(false)
        .accessibilityLabel("\(names[min(2, max(0, service))]) por detrás, déjale paso")
    }

    private func tutorialBubble(_ step: Int) -> some View {
        let icon = "arrow.left.and.right"
        let text = step == 0 ? "Desliza a los lados para cambiar de carril" : ""
        return VStack {
            Spacer()
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .black))
                Text(text)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Capsule().fill(Theme.sign.color.opacity(0.92)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 2))
            .padding(.bottom, buttons ? 120 : 70)
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    private var controlButtons: some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                padButton("chevron.left", "Carril izquierdo") { session.scene.requestMove(-1) }
                padButton("chevron.right", "Carril derecho") { session.scene.requestMove(1) }
            }
            .padding(.bottom, 24)
        }
    }

    private func padButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Circle().fill(.black.opacity(0.45)))
                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Pausa

    private var pauseButton: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    session.togglePause()
                } label: {
                    Image(systemName: session.paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(.black.opacity(0.45)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(session.paused ? "Reanudar" : "Pausa")
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .opacity(session.result == nil ? 1 : 0)
        .allowsHitTesting(session.result == nil)
    }

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Pausa")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                PillButton(title: "Continuar", icon: "play.fill") { session.setPaused(false) }
                PillButton(title: "Reiniciar", icon: "arrow.counterclockwise", style: .secondary) { onRetry() }
                PillButton(title: "Salir al menú", icon: "house.fill", style: .secondary) { onExit() }
            }
            .padding(22)
            .frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel.color))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .padding(24)
        }
    }
}

// MARK: - Resultados

private struct ResultOverlay: View {
    let result: RunResult
    let onRetry: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 16) {
                Text(result.mode == .daily ? "Ruta diaria" : "Partida libre")
                    .font(.system(size: 13, weight: .bold))
                    .tracking(2)
                    .textCase(.uppercase)
                    .foregroundStyle(.white.opacity(0.6))

                Text("\(result.score)")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)

                if result.challengeTarget > 0 {
                    HStack(spacing: 6) {
                        Image(systemName: result.score >= result.challengeTarget ? "checkmark.seal.fill" : "flag.fill")
                        Text(result.score >= result.challengeTarget
                             ? "Reto superado (\(result.challengeTarget))"
                             : "Reto no superado: \(result.challengeTarget)")
                    }
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(result.score >= result.challengeTarget ? Theme.sign.shade(1.7).color : Theme.danger.color)
                }

                if result.newBest {
                    HStack(spacing: 6) {
                        Image(systemName: "trophy.fill")
                        Text("Nuevo récord")
                    }
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.bg.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.amber.color))
                }

                VStack(spacing: 10) {
                    row("arrow.up.right", "Salidas tomadas", "\(result.exits)")
                    row("bolt.fill", "Cuasi-choques", "\(result.nearMisses)")
                    row("road.lanes", "Distancia", "\(result.meters) m")
                    row("eurosign.circle.fill", "Monedas ganadas", "+\(result.coins)")
                }
                .padding(.vertical, 6)

                if !result.achievementsDone.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(result.achievementsDone, id: \.self) { name in
                            HStack(spacing: 8) {
                                Image(systemName: "medal.fill")
                                Text("Logro: \(name)")
                                    .lineLimit(1)
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.amber.color)
                        }
                    }
                }

                if result.missionBonus > 0 {
                    VStack(spacing: 4) {
                        ForEach(result.missionsDone, id: \.self) { title in
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                Text(title)
                                    .lineLimit(1)
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        }
                        Text("Misión completada: +\(result.missionBonus) monedas")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.amber.color)
                    }
                }

                ShareLink(item: shareText) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Compartir resultado")
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.panelLight.color))
                }
                .buttonStyle(.plain)

                PillButton(title: "Otra vez", icon: "arrow.counterclockwise") { onRetry() }
                PillButton(title: "Menú", icon: "house.fill", style: .secondary) { onExit() }
            }
            .padding(24)
            .frame(maxWidth: 380)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.panel.color))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .padding(24)
        }
        .transition(.opacity)
    }

    private var shareText: String {
        let mode = result.mode == .daily ? "la ruta diaria" : "una partida libre"
        var text = "Salida: \(result.score) puntos en \(mode), \(result.exits) salidas, "
            + "\(result.nearMisses) cuasi-choques y \(result.meters) m. ¿Me superas?"
        if result.seed != 0 {
            text += "\nMi ruta y mi puntuación para retarte: \(Challenge(seed: result.seed, target: result.score).code)"
        }
        return text
    }

    private func row(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.sign.shade(1.7).color)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
    }
}


// MARK: - Lluvia en la cámara

/// Gotas que aparecen, resbalan un poco y se desvanecen sobre la pantalla.
private struct RainDrops: View {
    private func hash(_ n: Double) -> Double {
        let x = sin(n) * 43758.5453
        return x - x.rounded(.down)
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                for i in 0..<7 {
                    let n = Double(i)
                    let cycle = 3.0 + 2.5 * hash(n * 3.1)
                    let life = (t / cycle + hash(n * 1.7)).truncatingRemainder(dividingBy: 1)
                    let x = hash(n * 7.3) * size.width
                    let y = hash(n * 5.9) * size.height * 0.85 + life * 46
                    let r = 2 + 3 * hash(n * 2.2)
                    let alpha = sin(life * .pi) * 0.24
                    let rect = CGRect(x: x - r, y: y - r * 1.3, width: r * 2, height: r * 2.6)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(alpha * 0.55)))
                    ctx.fill(Path(ellipseIn: rect.insetBy(dx: r * 0.55, dy: r * 0.7).offsetBy(dx: -r * 0.2, dy: -r * 0.3)),
                             with: .color(.white.opacity(alpha)))
                }
            }
        }
    }
}
