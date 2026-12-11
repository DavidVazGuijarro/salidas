import Foundation
import SwiftUI

enum MissionKind: String, Codable, CaseIterable {
    case exits, nearMisses, coins, score, meters

    func title(_ target: Int) -> String {
        switch self {
        case .exits: return "Toma \(target) salidas"
        case .nearMisses: return "Haz \(target) cuasi-choques"
        case .coins: return "Gana \(target) monedas"
        case .score: return "Consigue \(target) puntos en una partida"
        case .meters: return "Recorre \(target) m"
        }
    }

    var symbol: String {
        switch self {
        case .exits: return "arrow.up.right"
        case .nearMisses: return "bolt.fill"
        case .coins: return "eurosign.circle.fill"
        case .score: return "star.fill"
        case .meters: return "road.lanes"
        }
    }

    /// Objetivos por dificultad (fácil, media, difícil).
    var targets: [Int] {
        switch self {
        case .exits: return [3, 5, 8]
        case .nearMisses: return [10, 20, 35]
        case .coins: return [40, 80, 140]
        case .score: return [3000, 6000, 10000]
        case .meters: return [1500, 3000, 5000]
        }
    }
}

struct Mission: Codable, Identifiable, Equatable {
    var kind: MissionKind
    var target: Int
    var reward: Int
    var progress = 0
    var done = false
    var id: String { kind.rawValue }

    var fraction: Double { min(1, Double(progress) / Double(max(1, target))) }

    /// Tres misiones por día, siempre las mismas para el mismo día.
    static func generate(day: Int) -> [Mission] {
        var g = SplitMix64(seed: UInt64(day) &* 0x9E37_79B9_7F4A_7C15 &+ 7)
        var kinds = MissionKind.allCases
        kinds.shuffle(using: &g)
        let rewards = [80, 140, 220]
        return kinds.prefix(3).map { kind in
            let tier = min(2, Int(Double.random(in: 0..<3, using: &g)))
            return Mission(kind: kind, target: kind.targets[tier], reward: rewards[tier])
        }
    }
}

struct SaveData: Codable {
    var best = 0
    var coins = 0
    var owned: [String] = ["urbano"]
    var selected = "urbano"
    var dailyKey = 0
    var dailyBest = 0
    var sound = true
    var haptics = true
    var runs = 0
    var exits = 0
    var nearMisses = 0
    // Opcionales: las partidas guardadas antes de las misiones siguen cargando.
    var missionDay: Int?
    var missions: [Mission]?
    var paintsOwned: [String]?
    var paint: String?
    var upgrades: [String: Int]?
}

/// Progreso del jugador. Se guarda en UserDefaults, sin cuentas ni servidor.
final class GameStore: ObservableObject {
    @Published private(set) var data: SaveData

    private let key = "salida.save.v1"

    init() {
        if let raw = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(SaveData.self, from: raw) {
            data = saved
        } else {
            data = SaveData()
        }
        let today = DailyRoute.dayKey()
        if data.missionDay != today {
            data.missionDay = today
            data.missions = Mission.generate(day: today)
            persist()
        }
    }

    /// Renueva las misiones si ha cambiado el día (por ejemplo, con la app abierta).
    func refreshMissions() {
        let today = DailyRoute.dayKey()
        guard data.missionDay != today else { return }
        update {
            $0.missionDay = today
            $0.missions = Mission.generate(day: today)
        }
    }

    private func persist() {
        if let raw = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(raw, forKey: key)
        }
    }

    private func update(_ change: (inout SaveData) -> Void) {
        var d = data
        change(&d)
        data = d
        persist()
    }

    // MARK: Consultas

    var dailyBestToday: Int {
        data.dailyKey == DailyRoute.dayKey() ? data.dailyBest : 0
    }

    /// Coche equipado, ya con la pintura elegida.
    var selectedCar: CarSpec {
        var car = CarCatalog.spec(data.selected)
        if let color = PaintCatalog.paint(data.paint).body { car.body = color }
        return car
    }

    func level(_ kind: UpgradeKind) -> Int { data.upgrades?[kind.rawValue] ?? 0 }

    func ownsPaint(_ paint: Paint) -> Bool {
        paint.price == 0 || (data.paintsOwned ?? []).contains(paint.id)
    }

    func owns(_ car: CarSpec) -> Bool { data.owned.contains(car.id) }

    // MARK: Acciones

    func select(_ car: CarSpec) {
        guard owns(car) else { return }
        update { $0.selected = car.id }
    }

    @discardableResult
    func buy(_ car: CarSpec) -> Bool {
        guard !owns(car), data.coins >= car.price else { return false }
        update {
            $0.coins -= car.price
            $0.owned.append(car.id)
            $0.selected = car.id
        }
        return true
    }

    func selectPaint(_ paint: Paint) {
        guard ownsPaint(paint) else { return }
        update { $0.paint = paint.id }
    }

    @discardableResult
    func buyPaint(_ paint: Paint) -> Bool {
        guard !ownsPaint(paint), data.coins >= paint.price else { return false }
        update {
            $0.coins -= paint.price
            var list = $0.paintsOwned ?? []
            list.append(paint.id)
            $0.paintsOwned = list
            $0.paint = paint.id
        }
        return true
    }

    @discardableResult
    func buyUpgrade(_ kind: UpgradeKind) -> Bool {
        let current = level(kind)
        guard current < kind.maxLevel else { return false }
        let cost = kind.price(at: current)
        guard data.coins >= cost else { return false }
        update {
            $0.coins -= cost
            var map = $0.upgrades ?? [:]
            map[kind.rawValue] = current + 1
            $0.upgrades = map
        }
        return true
    }

    func setSound(_ on: Bool) { update { $0.sound = on } }
    func setHaptics(_ on: Bool) { update { $0.haptics = on } }

    /// Aplica el resultado de una partida y marca si es récord.
    func commit(_ result: inout RunResult) {
        refreshMissions()
        var isRecord = false
        var bonus = 0
        var doneTitles: [String] = []
        let today = DailyRoute.dayKey()
        let score = result.score
        let mode = result.mode
        update { d in
            d.runs += 1
            d.exits += result.exits
            d.nearMisses += result.nearMisses
            d.coins += result.coins

            var list = d.missions ?? []
            for i in list.indices where !list[i].done {
                switch list[i].kind {
                case .exits: list[i].progress += result.exits
                case .nearMisses: list[i].progress += result.nearMisses
                case .coins: list[i].progress += result.coins
                case .meters: list[i].progress += result.meters
                case .score: list[i].progress = max(list[i].progress, result.score)
                }
                if list[i].progress >= list[i].target {
                    list[i].done = true
                    d.coins += list[i].reward
                    bonus += list[i].reward
                    doneTitles.append(list[i].kind.title(list[i].target))
                }
            }
            d.missions = list

            switch mode {
            case .daily:
                if d.dailyKey != today {
                    d.dailyKey = today
                    d.dailyBest = 0
                }
                if score > d.dailyBest {
                    d.dailyBest = score
                    isRecord = score > 0
                }
            case .free:
                if score > d.best {
                    d.best = score
                    isRecord = score > 0
                }
            }
        }
        result.newBest = isRecord
        result.missionBonus = bonus
        result.missionsDone = doneTitles
    }
}
