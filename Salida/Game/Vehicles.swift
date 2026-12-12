import Foundation
import CoreGraphics

enum VehicleKind: String {
    case car, van, truck, bike, boss

    /// Largo relativo al ancho del vehículo.
    var length: CGFloat {
        switch self {
        case .car: return 1.9
        case .van: return 2.3
        case .truck: return 3.3
        case .bike: return 1.5
        case .boss: return 6.2
        }
    }

    /// Ancho relativo al de un coche (la moto es mucho más estrecha).
    var widthFactor: CGFloat { self == .bike ? 0.5 : 1 }
}

/// Habilidad propia de algunos coches.
enum CarAbility: String, Hashable {
    case none, heavy, lucky, jumper

    var title: String {
        switch self {
        case .none: return ""
        case .heavy: return "Pesado"
        case .lucky: return "Afortunado"
        case .jumper: return "Saltarín"
        }
    }

    var detail: String {
        switch self {
        case .none: return ""
        case .heavy: return "Arrasa conos y aceite sin perder velocidad."
        case .lucky: return "Los potenciadores duran un 40 % más."
        case .jumper: return "Las rampas lo lanzan más lejos y dan el doble de puntos."
        }
    }
}

struct CarSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let kind: VehicleKind
    var body: RGB
    let accent: RGB
    let price: Int
    /// Multiplica la velocidad de cambio de carril.
    let handling: Double
    let lives: Int
    /// Multiplica los puntos de los cuasi-choques.
    let comboBonus: Double
    var ability: CarAbility = .none
}

enum CarCatalog {
    // Diseños propios y genéricos: nada de marcas ni modelos reales.
    static let all: [CarSpec] = [
        CarSpec(id: "urbano", name: "Urbano",
                detail: "Fiable y sin florituras. Perfecto para empezar.",
                kind: .car, body: RGB(0.95, 0.78, 0.15), accent: RGB(0.14, 0.14, 0.17),
                price: 0, handling: 1.0, lives: 4, comboBonus: 1.0),
        CarSpec(id: "compacto", name: "Compacto",
                detail: "Más ligero: cambia de carril más rápido.",
                kind: .car, body: RGB(0.20, 0.55, 0.95), accent: RGB(0.95, 0.95, 0.98),
                price: 400, handling: 1.2, lives: 4, comboBonus: 1.0),
        CarSpec(id: "furgo", name: "Furgoneta",
                detail: "Aguanta un golpe más, pero pesa al girar.",
                kind: .van, body: RGB(0.82, 0.84, 0.88), accent: RGB(0.85, 0.20, 0.20),
                price: 900, handling: 0.85, lives: 5, comboBonus: 0.9),
        CarSpec(id: "taxi", name: "Taxi",
                detail: "Los cuasi-choques puntúan un 30 % más.",
                kind: .car, body: RGB(0.09, 0.09, 0.11), accent: RGB(0.98, 0.80, 0.10),
                price: 1500, handling: 1.05, lives: 4, comboBonus: 1.3),
        CarSpec(id: "deportivo", name: "Deportivo",
                detail: "Muy ágil, pero aguanta un golpe menos.",
                kind: .car, body: RGB(0.86, 0.12, 0.18), accent: RGB(0.96, 0.96, 0.98),
                price: 2800, handling: 1.45, lives: 3, comboBonus: 1.15),
        CarSpec(id: "blindado", name: "Blindado",
                detail: "Cinco vidas, pero gira despacio. Para aguantar mucho.",
                kind: .van, body: RGB(0.28, 0.33, 0.28), accent: RGB(0.92, 0.80, 0.20),
                price: 3800, handling: 0.8, lives: 6, comboBonus: 0.9),
        CarSpec(id: "relampago", name: "Relámpago",
                detail: "El más ágil y el que más puntúa los combos.",
                kind: .car, body: RGB(0.55, 0.22, 0.95), accent: RGB(0.98, 0.98, 1.0),
                price: 4500, handling: 1.6, lives: 3, comboBonus: 1.4),
        CarSpec(id: "excavadora", name: "Excavadora",
                detail: "Pesada: arrasa conos y aceite sin perder velocidad.",
                kind: .van, body: RGB(0.98, 0.74, 0.10), accent: RGB(0.15, 0.15, 0.17),
                price: 5200, handling: 0.8, lives: 5, comboBonus: 0.9, ability: .heavy),
        CarSpec(id: "cometa", name: "Cometa",
                detail: "Afortunado: los potenciadores duran un 40 % más.",
                kind: .car, body: RGB(0.10, 0.78, 0.74), accent: RGB(0.98, 0.98, 1.0),
                price: 6200, handling: 1.3, lives: 4, comboBonus: 1.1, ability: .lucky),
        CarSpec(id: "saltarin", name: "Saltarín",
                detail: "Las rampas lo lanzan más lejos y dan el doble de puntos.",
                kind: .car, body: RGB(0.96, 0.36, 0.56), accent: RGB(0.14, 0.14, 0.17),
                price: 7500, handling: 1.25, lives: 4, comboBonus: 1.1, ability: .jumper)
    ]

    static func spec(_ id: String) -> CarSpec {
        all.first { $0.id == id } ?? all[0]
    }

    /// Colores del tráfico: (carrocería, detalle).
    static let traffic: [(RGB, RGB)] = [
        (RGB(0.80, 0.80, 0.83), RGB(0.30, 0.30, 0.35)),
        (RGB(0.16, 0.16, 0.19), RGB(0.55, 0.55, 0.60)),
        (RGB(0.74, 0.16, 0.16), RGB(0.90, 0.90, 0.92)),
        (RGB(0.20, 0.38, 0.72), RGB(0.90, 0.90, 0.92)),
        (RGB(0.24, 0.52, 0.34), RGB(0.90, 0.90, 0.92)),
        (RGB(0.90, 0.58, 0.16), RGB(0.20, 0.20, 0.24)),
        (RGB(0.55, 0.55, 0.60), RGB(0.15, 0.15, 0.18))
    ]
}


/// Pinturas: se compran una vez y valen para cualquier coche.
struct Paint: Identifiable, Hashable {
    let id: String
    let name: String
    let body: RGB?
    let price: Int
}

enum PaintCatalog {
    static let all: [Paint] = [
        Paint(id: "original", name: "Original", body: nil, price: 0),
        Paint(id: "rojo", name: "Rojo pasión", body: RGB(0.86, 0.12, 0.15), price: 120),
        Paint(id: "azul", name: "Azul cobalto", body: RGB(0.14, 0.36, 0.88), price: 120),
        Paint(id: "negro", name: "Negro mate", body: RGB(0.09, 0.09, 0.11), price: 150),
        Paint(id: "perla", name: "Blanco perla", body: RGB(0.95, 0.95, 0.97), price: 150),
        Paint(id: "lima", name: "Verde lima", body: RGB(0.46, 0.80, 0.14), price: 120),
        Paint(id: "violeta", name: "Violeta", body: RGB(0.55, 0.26, 0.86), price: 180),
        Paint(id: "naranja", name: "Naranja", body: RGB(1.0, 0.50, 0.08), price: 120),
        Paint(id: "rosa", name: "Rosa", body: RGB(0.96, 0.42, 0.66), price: 180)
    ]

    static func paint(_ id: String?) -> Paint {
        all.first { $0.id == id } ?? all[0]
    }
}

/// Mejoras permanentes.
enum UpgradeKind: String, CaseIterable, Identifiable {
    case magnet, turbo, hearts

    var id: String { rawValue }

    var name: String {
        switch self {
        case .magnet: return "Imán potente"
        case .turbo: return "Turbo largo"
        case .hearts: return "Carrocería reforzada"
        }
    }

    var detail: String {
        switch self {
        case .magnet: return "+2 s de imán por nivel"
        case .turbo: return "+1 s de turbo por nivel"
        case .hearts: return "+1 vida por nivel"
        }
    }

    var symbol: String {
        switch self {
        case .magnet: return "magnet"
        case .turbo: return "bolt.fill"
        case .hearts: return "heart.fill"
        }
    }

    var maxLevel: Int { self == .hearts ? 2 : 3 }

    func price(at level: Int) -> Int {
        (self == .hearts ? 600 : 250) * (level + 1)
    }
}
