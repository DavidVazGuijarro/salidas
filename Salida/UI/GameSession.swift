import SwiftUI
import SpriteKit

/// Puente entre la escena de SpriteKit y la interfaz SwiftUI (HUD, pausa, resultados).
final class GameSession: ObservableObject {

    struct Banner: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let kind: BannerKind
    }

    @Published var score = 0
    @Published var lives: Int
    @Published var maxLives: Int
    @Published var combo = 0
    @Published var comboProgress = 0.0
    @Published var stageNumber = 1
    @Published var stageName = ""
    @Published var speedKmh = 0
    @Published var exitDistance: Int?
    @Published var powers: [PowerStatus] = []
    @Published var banner: Banner?
    @Published var paused = false
    @Published var result: RunResult?
    @Published var weather: Weather = .clear
    @Published var siren: Int?
    /// Paso del tutorial: 0 moverse (nil = sin tutorial).
    @Published var tutorial: Int?
    private var tutorialCount = 0

    let scene: GameScene
    let mode: GameMode
    private let store: GameStore
    private var finishedHandled = false

    init(mode: GameMode, store: GameStore) {
        let car = store.selectedCar
        let scene = GameScene(size: CGSize(width: 390, height: 844))
        scene.mode = mode
        scene.car = car
        scene.soundOn = store.data.sound
        scene.hapticsOn = store.data.haptics
        scene.magnetBonus = Double(store.level(.magnet)) * 2
        scene.turboBonus = Double(store.level(.turbo))
        scene.bonusLives = store.level(.hearts)
        if mode == .daily, UserDefaults.standard.bool(forKey: "salida.ghost"), store.data.ghostDay == DailyRoute.dayKey() {
            scene.ghostTrack = store.data.ghost ?? []
        }
        scene.plate = store.data.plate ?? ""
        if mode == .free, let challenge = store.pendingChallenge {
            scene.seedOverride = challenge.seed
            scene.challengeTarget = challenge.target
            store.pendingChallenge = nil
        }
        tutorial = store.data.runs == 0 ? 0 : nil

        self.scene = scene
        self.mode = mode
        self.store = store
        self.lives = car.lives + store.level(.hearts)
        self.maxLives = car.lives + store.level(.hearts)

        scene.onEvent = { [weak self] event in
            self?.handle(event)
        }
        scene.onAction = { [weak self] action in
            self?.noteAction(action)
        }
    }

    /// Avanza el tutorial cuando se hace el gesto que se está enseñando.
    private func noteAction(_ action: Int) {
        guard let step = tutorial, step == action else { return }
        tutorialCount += 1
        if tutorialCount >= (step == 0 ? 3 : 1) {
            tutorialCount = 0
            tutorial = nil
        }
    }

    private func handle(_ event: SceneEvent) {
        switch event {
        case .score(let value):
            if score != value { score = value }
        case .lives(let value):
            lives = value
        case .combo(let count, let progress):
            combo = count
            comboProgress = progress
        case .stage(let number, let name):
            stageNumber = number
            stageName = name
        case .speed(let value):
            speedKmh = value
        case .exitDistance(let meters):
            exitDistance = meters
        case .powers(let list):
            powers = list
        case .weather(let value):
            if weather != value { weather = value }
        case .siren(let value):
            siren = value
        case .banner(let text, let kind):
            showBanner(text, kind)
        case .finished(let raw):
            guard !finishedHandled else { return }
            finishedHandled = true
            var final = raw
            store.commit(&final)
            result = final
            banner = nil
            exitDistance = nil
            let daily = final.mode == .daily
            let points = final.score
            Task {
                await GameCenterManager.shared.submit(score: points, daily: daily)
            }
        }
    }

    func showBanner(_ text: String, _ kind: BannerKind) {
        let item = Banner(text: text, kind: kind)
        banner = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) { [weak self] in
            if self?.banner?.id == item.id {
                self?.banner = nil
            }
        }
    }

    func setPaused(_ value: Bool) {
        guard result == nil else { return }
        paused = value
        scene.isPaused = value
        scene.muteEngine(value)
    }

    func togglePause() {
        setPaused(!paused)
    }

    func teardown() {
        scene.stopGame()
    }
}
