import Foundation

/// Generador pseudoaleatorio determinista (SplitMix64).
/// Con la misma semilla produce siempre la misma secuencia: es lo que hace
/// que la ruta diaria sea idéntica para todos los jugadores.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum DailyRoute {
    /// Día en formato yyyymmdd, siempre en hora de Madrid para que todos compartan ruta.
    static func dayKey(_ date: Date = Date()) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 2026) * 10_000 + (c.month ?? 1) * 100 + (c.day ?? 1)
    }

    static func seed(_ date: Date = Date()) -> UInt64 {
        UInt64(dayKey(date)) &* 2_654_435_761 &+ 0xA5A5
    }

    static func title(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        f.dateFormat = "EEEE d 'de' MMMM"
        return f.string(from: date).capitalized
    }
}
