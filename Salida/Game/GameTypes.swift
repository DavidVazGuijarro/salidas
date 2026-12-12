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
    var achievementsDone: [String] = []
    var bosses = 0
    var ducks = 0
    var bestCombo = 0
    /// Semilla de la ruta jugada (para retar a otra persona con la misma).
    var seed: UInt64 = 0
    /// Objetivo de un reto aceptado (0 si no hay reto).
    var challengeTarget = 0
    /// Trayectoria de la partida (posición lateral cada 0,1 s) para el fantasma.
    var ghost: [Float] = []
    /// Monedas de bonificación por misiones completadas en esta partida.
    var missionBonus = 0
    var missionsDone: [String] = []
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
    case powers([PowerStatus])
    case weather(Weather)
    /// Vehículo prioritario en camino: 0 ambulancia, 1 policía, 2 bomberos (nil = ninguno).
    case siren(Int?)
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
        StageStyle(name: "Montaña", grass: RGB(0.38, 0.43, 0.47), deco: RGB(0.20, 0.30, 0.30), asphalt: RGB(0.20, 0.21, 0.24)),
        StageStyle(name: "Desierto", grass: RGB(0.80, 0.62, 0.36), deco: RGB(0.36, 0.48, 0.22), asphalt: RGB(0.20, 0.19, 0.19)),
        StageStyle(name: "Nieve", grass: RGB(0.90, 0.93, 0.96), deco: RGB(0.14, 0.34, 0.24), asphalt: RGB(0.22, 0.23, 0.26)),
        StageStyle(name: "Ciudad", grass: RGB(0.34, 0.35, 0.38), deco: RGB(0.45, 0.50, 0.58), asphalt: RGB(0.12, 0.12, 0.14))
    ]
}

final class Vehicle {
    let node: SKSpriteNode
    let kind: VehicleKind
    var laneIndex: Int
    var passed = false
    var hit = false
    var minGap: CGFloat = .greatestFiniteMagnitude
    /// Colores de la carrocería (los usa la vista 3D).
    var body = RGB(0.5, 0.5, 0.5)
    var accent = RGB(0.1, 0.1, 0.1)
    /// Ambulancia: lleva luces de emergencia parpadeando.
    var emergency = false
    /// Se ha saltado por encima de este coche.
    var jumped = false
    /// Motos: cambian de carril tras avisar con los faros.
    var swerveDir = 0
    var swerveTo = 0
    var swerving = false
    var didSwerve = false
    var warn = 0.0
    /// Vehículo prioritario (ambulancia, policía, bomberos): viene por detrás más rápido que el jugador.
    var priority = false
    /// Servicio del prioritario: 0 ambulancia, 1 policía, 2 bomberos (-1 si no lo es).
    var service = -1
    /// Variante de la patrulla (0 SUV, 1 SUV de Trànsit, 2 furgón blanco, 3 furgón azul, 4 moto).
    var variant = 0
    /// Carrocería del turismo (0 berlina, 1 compacto, 2 SUV, 3 familiar, 4 deportivo).
    var style = 0
    /// Bomberos aparcados junto al incendio: han dejado la carretera y echan agua.
    var parked = false
    /// Velocidad del cambio de carril (carriles por segundo); más lenta al incorporarse por obras.
    var swerveSpeed = 2.2
    var parkT = 0.0
    /// Taxi (amarillo, con cartel en el techo): protesta más con la bocina.
    var taxi = false
    /// Ladrón que huye de la policía: va más lento que el tráfico y cambia de carril sin avisar.
    var thief = false
    var erratic = 0.0
    /// Carril del jugador al acercarse y si se ha movido para esquivarlo.
    var watchLane = -1
    var moved = false

    init(node: SKSpriteNode, kind: VehicleKind, laneIndex: Int) {
        self.node = node
        self.kind = kind
        self.laneIndex = laneIndex
    }
}


/// Potenciadores que se recogen en la carretera.
enum PowerKind: Int, CaseIterable {
    case magnet, shield, turbo, double, repair

    var title: String {
        switch self {
        case .magnet: return "Imán de monedas"
        case .shield: return "Escudo"
        case .turbo: return "Turbo"
        case .double: return "Puntos x2"
        case .repair: return "+1 vida"
        }
    }

    var symbol: String {
        switch self {
        case .magnet: return "magnet"
        case .shield: return "shield.fill"
        case .turbo: return "bolt.fill"
        case .double: return "multiply.circle.fill"
        case .repair: return "heart.fill"
        }
    }

    var color: RGB {
        switch self {
        case .magnet: return RGB(0.93, 0.25, 0.30)
        case .shield: return RGB(0.25, 0.65, 1.00)
        case .turbo: return RGB(1.00, 0.62, 0.10)
        case .double: return RGB(0.70, 0.40, 1.00)
        case .repair: return RGB(0.20, 0.78, 0.45)
        }
    }
}

struct PowerStatus: Equatable, Identifiable {
    let kind: PowerKind
    /// 0...1 del tiempo restante (el escudo siempre marca 1 hasta que se rompe).
    let fraction: Double
    var id: Int { kind.rawValue }
}
