import Foundation
import CoreGraphics

enum VehicleKind: String {
    case car, van, truck

    /// Largo relativo al ancho del vehículo.
    var length: CGFloat {
        switch self {
        case .car: return 1.9
        case .van: return 2.3
        case .truck: return 3.3
        }
    }
}

struct CarSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let kind: VehicleKind
    let body: RGB
    let accent: RGB
    let price: Int
    /// Multiplica la velocidad de cambio de carril.
    let handling: Double
    let lives: Int
    /// Multiplica los puntos de los cuasi-choques.
    let comboBonus: Double
}

enum CarCatalog {
    // Diseños propios y genéricos: nada de marcas ni modelos reales.
    static let all: [CarSpec] = [
        CarSpec(id: "urbano", name: "Urbano",
                detail: "Fiable y sin florituras. Perfecto para empezar.",
                kind: .car, body: RGB(0.95, 0.78, 0.15), accent: RGB(0.14, 0.14, 0.17),
                price: 0, handling: 1.0, lives: 3, comboBonus: 1.0),
        CarSpec(id: "compacto", name: "Compacto",
                detail: "Más ligero: cambia de carril más rápido.",
                kind: .car, body: RGB(0.20, 0.55, 0.95), accent: RGB(0.95, 0.95, 0.98),
                price: 400, handling: 1.2, lives: 3, comboBonus: 1.0),
        CarSpec(id: "furgo", name: "Furgoneta",
                detail: "Aguanta un golpe más, pero pesa al girar.",
                kind: .van, body: RGB(0.82, 0.84, 0.88), accent: RGB(0.85, 0.20, 0.20),
                price: 900, handling: 0.85, lives: 4, comboBonus: 0.9),
        CarSpec(id: "taxi", name: "Taxi",
                detail: "Los cuasi-choques puntúan un 30 % más.",
                kind: .car, body: RGB(0.09, 0.09, 0.11), accent: RGB(0.98, 0.80, 0.10),
                price: 1500, handling: 1.05, lives: 3, comboBonus: 1.3),
        CarSpec(id: "deportivo", name: "Deportivo",
                detail: "Muy ágil, pero aguanta un golpe menos.",
                kind: .car, body: RGB(0.86, 0.12, 0.18), accent: RGB(0.96, 0.96, 0.98),
                price: 2800, handling: 1.45, lives: 2, comboBonus: 1.15)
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
