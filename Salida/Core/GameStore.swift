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

struct Achievement: Identifiable {
    let id: String
    let name: String
    let detail: String
    let symbol: String
    let test: (SaveData) -> Bool
}

enum AchievementCatalog {
    static let all: [Achievement] = [
        Achievement(id: "salida1", name: "Primera salida", detail: "Toma una salida.",
                    symbol: "arrow.up.right") { $0.exits >= 1 },
        Achievement(id: "salida25", name: "Conductor de salidas", detail: "Toma 25 salidas en total.",
                    symbol: "arrow.triangle.turn.up.right.diamond.fill") { $0.exits >= 25 },
        Achievement(id: "cerca50", name: "Sangre fría", detail: "50 cuasi-choques en total.",
                    symbol: "bolt.fill") { $0.nearMisses >= 50 },
        Achievement(id: "cerca300", name: "Al límite", detail: "300 cuasi-choques en total.",
                    symbol: "bolt.horizontal.fill") { $0.nearMisses >= 300 },
        Achievement(id: "puntos5k", name: "Buen ritmo", detail: "Llega a 5.000 puntos.",
                    symbol: "star.fill") { max($0.best, $0.dailyBest) >= 5000 },
        Achievement(id: "puntos15k", name: "Leyenda de la autopista", detail: "Llega a 15.000 puntos.",
                    symbol: "star.circle.fill") { max($0.best, $0.dailyBest) >= 15000 },
        Achievement(id: "partidas10", name: "Habitual", detail: "Juega 10 partidas.",
                    symbol: "flag.checkered") { $0.runs >= 10 },
        Achievement(id: "km10", name: "Largo recorrido", detail: "Recorre 10 km en total.",
                    symbol: "road.lanes") { ($0.totalMeters ?? 0) >= 10_000 },
        Achievement(id: "monedas1000", name: "Ahorrador", detail: "Gana 1.000 monedas en total.",
                    symbol: "eurosign.circle.fill") { ($0.totalCoins ?? 0) >= 1000 },
        Achievement(id: "racha7", name: "Constante", detail: "Racha de 7 días con el cofre diario.",
                    symbol: "flame.fill") { ($0.streak ?? 0) >= 7 },
        Achievement(id: "garaje3", name: "Coleccionista", detail: "Ten 3 coches en el garaje.",
                    symbol: "car.2.fill") { $0.owned.count >= 3 },
        Achievement(id: "pintura", name: "Estilo propio", detail: "Compra una pintura.",
                    symbol: "paintpalette.fill") { !($0.paintsOwned ?? []).isEmpty },
        Achievement(id: "salida250", name: "Viajero incansable", detail: "Toma 250 salidas en total.",
                    symbol: "arrow.triangle.branch") { $0.exits >= 250 },
        Achievement(id: "salida1000", name: "Mil salidas", detail: "Toma 1.000 salidas en total.",
                    symbol: "signpost.right.and.left.fill") { $0.exits >= 1000 },
        Achievement(id: "km100", name: "Vuelta al mundo", detail: "Recorre 100 km en total.",
                    symbol: "globe.europe.africa.fill") { ($0.totalMeters ?? 0) >= 100_000 },
        Achievement(id: "jefe1", name: "Gigante derribado", detail: "Supera a un jefe de tramo.",
                    symbol: "truck.box.fill") { ($0.bosses ?? 0) >= 1 },
        Achievement(id: "jefe10", name: "Cazajefes", detail: "Supera a 10 jefes de tramo.",
                    symbol: "crown.fill") { ($0.bosses ?? 0) >= 10 },
        Achievement(id: "agachar", name: "Bajo el pórtico", detail: "Pasa agachado bajo 20 pórticos.",
                    symbol: "arrow.down.to.line") { ($0.ducks ?? 0) >= 20 },
        Achievement(id: "combo20", name: "Racha perfecta", detail: "Encadena un combo de 20.",
                    symbol: "flame.circle.fill") { ($0.bestCombo ?? 0) >= 20 },
        Achievement(id: "reto1", name: "Reto aceptado", detail: "Supera la puntuación de un reto.",
                    symbol: "person.2.fill") { ($0.challengesWon ?? 0) >= 1 },
        Achievement(id: "garaje6", name: "Gran flota", detail: "Ten 6 coches en el garaje.",
                    symbol: "car.side.fill") { $0.owned.count >= 6 }
    ]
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
    var achievements: [String]?
    var lastChestDay: Int?
    var streak: Int?
    var totalMeters: Int?
    var totalCoins: Int?
    var ghost: [Float]?
    var ghostDay: Int?
    var plate: String?
    var seasonKey: Int?
    var seasonXP: Int?
    var seasonClaimed: Int?
    var bosses: Int?
    var ducks: Int?
    var bestCombo: Int?
    var challengesWon: Int?
}

/// Reto de otra persona: misma ruta (semilla) y una puntuación que superar.
struct Challenge: Equatable {
    var seed: UInt64
    var target: Int

    var code: String { "SALIDA-\(String(seed, radix: 16, uppercase: true))-\(target)" }

    /// Acepta el código suelto o dentro de un mensaje más largo.
    static func parse(_ text: String) -> Challenge? {
        let up = text.uppercased()
        guard let range = up.range(of: "SALIDA-[0-9A-F]+-[0-9]+", options: .regularExpression) else { return nil }
        let parts = up[range].split(separator: "-")
        guard parts.count == 3, let seed = UInt64(parts[1], radix: 16), let target = Int(parts[2]), seed > 0 else { return nil }
        return Challenge(seed: seed, target: target)
    }
}

/// Temporada mensual: la puntuación de cada partida suma experiencia y desbloquea premios.
enum Season {
    static let tiers = 12

    /// Experiencia que cuesta cada escalón.
    static func cost(_ tier: Int) -> Int { 2500 + 500 * tier }

    /// Experiencia acumulada necesaria para completar el escalón `tier` (empezando en 0).
    static func cumulative(_ tier: Int) -> Int {
        (0...tier).reduce(0) { $0 + cost($1) }
    }

    static func reward(_ tier: Int) -> Int { 120 + 40 * tier }

    static func title(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        f.dateFormat = "LLLL yyyy"
        return f.string(from: date).capitalized
    }
}

/// Progreso del jugador. Se guarda en UserDefaults, sin cuentas ni servidor.
final class GameStore: ObservableObject {
    @Published private(set) var data: SaveData

    private let key = "salida.save.v1"
    /// Reto que se jugará en la próxima partida libre (no se guarda).
    var pendingChallenge: Challenge?
    private var cloudObserver: NSObjectProtocol?

    init() {
        var loaded = SaveData()
        if let raw = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(SaveData.self, from: raw) {
            loaded = saved
        }
        // iCloud (si la app tiene la capacidad activada): gana la copia con más partidas.
        if let raw = NSUbiquitousKeyValueStore.default.data(forKey: key),
           let cloud = try? JSONDecoder().decode(SaveData.self, from: raw),
           cloud.runs > loaded.runs {
            loaded = cloud
        }
        data = loaded
        let today = DailyRoute.dayKey()
        if data.missionDay != today {
            data.missionDay = today
            data.missions = Mission.generate(day: today)
            persist()
        }
        cloudObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            guard let self,
                  let raw = NSUbiquitousKeyValueStore.default.data(forKey: self.key),
                  let cloud = try? JSONDecoder().decode(SaveData.self, from: raw),
                  cloud.runs > self.data.runs else { return }
            self.data = cloud
            UserDefaults.standard.set(raw, forKey: self.key)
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
            NSUbiquitousKeyValueStore.default.set(raw, forKey: key)
            NSUbiquitousKeyValueStore.default.synchronize()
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

    var chestAvailable: Bool { data.lastChestDay != DailyRoute.dayKey() }

    var streak: Int { data.streak ?? 0 }

    private var seasonKeyNow: Int { DailyRoute.dayKey() / 100 }
    var seasonXP: Int { data.seasonKey == seasonKeyNow ? (data.seasonXP ?? 0) : 0 }
    var seasonClaimed: Int { data.seasonKey == seasonKeyNow ? (data.seasonClaimed ?? 0) : 0 }

    /// Escalones ya completados con la experiencia actual.
    var seasonReached: Int {
        var n = 0
        while n < Season.tiers && seasonXP >= Season.cumulative(n) { n += 1 }
        return n
    }

    func hasAchievement(_ a: Achievement) -> Bool { (data.achievements ?? []).contains(a.id) }

    // MARK: Acciones

    /// Abre el cofre del día: más monedas cuanto más larga es la racha. Devuelve el premio.
    @discardableResult
    func claimChest() -> Int {
        guard chestAvailable else { return 0 }
        let today = DailyRoute.dayKey()
        let yesterday = DailyRoute.dayKey(Date().addingTimeInterval(-86_400))
        var reward = 0
        update { d in
            let next = d.lastChestDay == yesterday ? (d.streak ?? 0) + 1 : 1
            d.streak = next
            d.lastChestDay = today
            reward = 40 + 20 * min(next, 7)
            d.coins += reward
        }
        _ = unlockAchievements()
        return reward
    }

    /// Desbloquea los logros cuyo requisito ya se cumple y devuelve sus nombres.
    @discardableResult
    func unlockAchievements() -> [String] {
        let have = Set(data.achievements ?? [])
        let fresh = AchievementCatalog.all.filter { !have.contains($0.id) && $0.test(data) }
        guard !fresh.isEmpty else { return [] }
        update { $0.achievements = Array(have) + fresh.map { $0.id } }
        return fresh.map { $0.name }
    }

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
        _ = unlockAchievements()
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
        _ = unlockAchievements()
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

    /// Cobra el siguiente premio de temporada ya alcanzado. Devuelve las monedas.
    @discardableResult
    func claimSeasonTier() -> Int {
        guard seasonClaimed < seasonReached else { return 0 }
        let tier = seasonClaimed
        let reward = Season.reward(tier)
        let key = seasonKeyNow
        update { d in
            if d.seasonKey != key {
                d.seasonKey = key
                d.seasonXP = 0
                d.seasonClaimed = 0
            }
            d.seasonClaimed = tier + 1
            d.coins += reward
        }
        return reward
    }

    func setPlate(_ text: String) {
        let clean = String(text.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == " " }.prefix(8))
        update { $0.plate = clean }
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
            d.totalMeters = (d.totalMeters ?? 0) + result.meters
            d.totalCoins = (d.totalCoins ?? 0) + result.coins
            d.bosses = (d.bosses ?? 0) + result.bosses
            d.ducks = (d.ducks ?? 0) + result.ducks
            d.bestCombo = max(d.bestCombo ?? 0, result.bestCombo)
            if result.challengeTarget > 0 && result.score >= result.challengeTarget {
                d.challengesWon = (d.challengesWon ?? 0) + 1
            }
            let seasonKey = DailyRoute.dayKey() / 100
            if d.seasonKey != seasonKey {
                d.seasonKey = seasonKey
                d.seasonXP = 0
                d.seasonClaimed = 0
            }
            d.seasonXP = (d.seasonXP ?? 0) + result.score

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
                    if score > 0 && !result.ghost.isEmpty {
                        d.ghost = result.ghost
                        d.ghostDay = today
                    }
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
        result.achievementsDone = unlockAchievements()
    }
}
