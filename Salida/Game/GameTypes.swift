import SpriteKit

enum GameMode: Hashable {
    /// Misma ruta para todo el mundo durante el día (misma semilla).
    case daily
    /// Ruta aleatoria.
    case free
}

struct RunResult: Equatable {
    var score = 0
    var exits = 0
    var nearMisses = 0
    var meters = 0
    var coins = 0
    var mode: GameMode = .free
    var newBest = false
}

enum BannerKind {
    case info, good, bad
}

/// Lo que la escena le cuenta a la interfaz SwiftUI.
enum SceneEvent {
    case score(Int)
    case lives(Int)
    case combo(Int, Double)
    case stage(Int, String)
    case speed(Int)
    case banner(String, BannerKind)
    case exitDistance(Int?)
    case finished(RunResult)
}

enum Weather: CaseIterable {
    case clear, rain, night, fog
}

struct StageStyle {
    let name: String
    let grass: RGB
    let deco: RGB
    let asphalt: RGB

    static let all: [StageStyle] = [
        StageStyle(name: "Campo", grass: RGB(0.16, 0.38, 0.20), deco: RGB(0.10, 0.32, 0.15), asphalt: RGB(0.17, 0.18, 0.20)),
        StageStyle(name: "Costa", grass: RGB(0.78, 0.70, 0.48), deco: RGB(0.22, 0.52, 0.34), asphalt: RGB(0.19, 0.20, 0.23)),
        StageStyle(name: "Otoño", grass: RGB(0.42, 0.31, 0.15), deco: RGB(0.80, 0.38, 0.10), asphalt: RGB(0.16, 0.16, 0.18)),
        StageStyle(name: "Montaña", grass: RGB(0.38, 0.43, 0.47), deco: RGB(0.20, 0.30, 0.30), asphalt: RGB(0.20, 0.21, 0.24))
    ]
}

final class Vehicle {
    let node: SKSpriteNode
    let kind: VehicleKind
    let laneIndex: Int
    var passed = false
    var hit = false
    var minGap: CGFloat = .greatestFiniteMagnitude
    /// Colores de la carrocería (los usa la vista 3D).
    var body = RGB(0.5, 0.5, 0.5)
    var accent = RGB(0.1, 0.1, 0.1)

    init(node: SKSpriteNode, kind: VehicleKind, laneIndex: Int) {
        self.node = node
        self.kind = kind
        self.laneIndex = laneIndex
    }
}
