import Foundation
import SwiftUI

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

    var selectedCar: CarSpec { CarCatalog.spec(data.selected) }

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

    func setSound(_ on: Bool) { update { $0.sound = on } }
    func setHaptics(_ on: Bool) { update { $0.haptics = on } }

    /// Aplica el resultado de una partida y marca si es récord.
    func commit(_ result: inout RunResult) {
        var isRecord = false
        let today = DailyRoute.dayKey()
        let score = result.score
        let mode = result.mode
        update { d in
            d.runs += 1
            d.exits += result.exits
            d.nearMisses += result.nearMisses
            d.coins += result.coins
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
    }
}
