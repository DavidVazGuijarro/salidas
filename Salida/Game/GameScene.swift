import SpriteKit
import CoreGraphics
import Foundation

private final class Coin {
    let node: SKSpriteNode
    let lane: Int
    var taken = false

    init(node: SKSpriteNode, lane: Int) {
        self.node = node
        self.lane = lane
    }
}

/// Potenciador recogible: viaja con el tráfico.
private final class Pickup {
    let node: SKSpriteNode
    let lane: Int
    let kind: PowerKind
    var taken = false

    init(node: SKSpriteNode, lane: Int, kind: PowerKind) {
        self.node = node
        self.lane = lane
        self.kind = kind
    }
}

private enum HazardKind {
    case pothole, crack, ramp, cones, oil, toll, gantry, puddle, arrowL, arrowR, panelL, panelR, workLine, signWorks, signCloseL, signCloseR, signOpenL, signOpenR, signEnd
}

/// Obstáculo pegado al asfalto (se mueve con el suelo, no con el tráfico).
private final class Hazard {
    let node: SKSpriteNode
    let kind: HazardKind
    let lane: Int
    var dx: CGFloat = 0
    var done = false

    init(node: SKSpriteNode, kind: HazardKind, lane: Int) {
        self.node = node
        self.kind = kind
        self.lane = lane
    }
}

/// Autopista cenital: 4 carriles + un carril derecho que solo se abre en las salidas.
/// Carril 0 = izquierda ... 3 = último carril normal, 4 = carril de salida.
final class GameScene: SKScene {

    // MARK: - Configuración (la fija la sesión antes de mostrar la escena)

    var mode: GameMode = .free
    var car: CarSpec = CarCatalog.all[0]
    var soundOn = true
    var hapticsOn = true
    var onEvent: ((SceneEvent) -> Void)?
    /// Se llama al final de cada fotograma (la vista 3D se sincroniza aquí).
    var onFrame: (() -> Void)?
    /// Texto flotante (puntos, avisos) para la vista 3D: texto, posición 2D y color.
    var onFloat: ((String, CGPoint, SKColor) -> Void)?
    fileprivate var shakeKick: CGFloat = 0

    // MARK: - Nodos

    private let world = SKNode()
    private let fx = SKNode()
    private let vehiclesNode = SKNode()
    private var bgNode = SKNode()
    private var dashContainer = SKNode()
    private var roadTexContainer = SKNode()
    private var roadTexTile: CGFloat = 1
    private var exhaust: SKEmitterNode?
    private var decoContainer = SKNode()
    private var weatherNode: SKNode?
    private var beamNode: SKSpriteNode?
    private var exitNode: SKNode?
    private var player: SKSpriteNode!

    // MARK: - Métricas (dependen del tamaño de la ventana)

    private var unit: CGFloat = 1
    private var laneW: CGFloat = 70
    private var roadLeft: CGFloat = 0
    private var playerY: CGFloat = 160
    private var dashPeriod: CGFloat = 100
    private var decoPeriod: CGFloat = 600

    private var carW: CGFloat { laneW * 0.6 }
    private var currentStyle: StageStyle { StageStyle.all[stage % StageStyle.all.count] }

    private func laneX(_ lane: Int) -> CGFloat { roadLeft + laneW * (CGFloat(lane) + 0.5) }
    private func vehicleSize(_ kind: VehicleKind) -> CGSize {
        CGSize(width: carW * kind.widthFactor, height: carW * kind.length)
    }

    private func computeMetrics() {
        unit = max(0.6, size.height / 800)
        laneW = max(36, min(size.width / 5.4, size.height / 8.5, 112))
        roadLeft = (size.width - laneW * 5) / 2
        playerY = size.height * 0.2
    }

    // MARK: - Estado de la partida

    private var isSetUp = false
    private var running = false
    private var finished = false
    private var dying = false
    private var dyingTimer = 0.0
    private var lastTime: TimeInterval = 0

    private var elapsed = 0.0
    private var launch = 0.0
    private var roadSpeed: CGFloat = 0
    private var distance: CGFloat = 0

    private var baseSeed: UInt64 = 1
    private var rng = SplitMix64(seed: 1)
    private var stage = 0
    private var stageTime = 0.0
    private var stageDuration = 28.0
    private var closing: CGFloat = 0.45
    private var weather: Weather = .clear

    private var rowProgress: CGFloat = 0
    private var rowThreshold: CGFloat = 0
    private var rowGrace = 1.0
    private var prevFree: Set<Int> = [0, 1, 2, 3]
    private var vehicles: [Vehicle] = []
    private var coins: [Coin] = []
    private var hazards: [Hazard] = []
    private var sinceRamp = 0.0
    private var pickups: [Pickup] = []
    private var rowsSincePower = 0
    private var magnetTime = 0.0
    private var turboTime = 0.0
    private var doubleTime = 0.0
    private var shieldOn = false
    private var turboBoost: CGFloat = 0
    private var slipTime = 0.0
    private var slipPushTime = 0.0
    private var slipPushDir = 1
    private var closedLane: Int?
    private var closeRows = 0
    private var closeTotal = 0
    /// Filas iniciales de flechas (3 a 5) antes de que empiecen los conos.
    private var closeArrows = 0
    /// Presupuesto de eventos: tras un evento grande (obras, urgencia, orden policial, túnel) no empieza otro hasta pasado un rato.
    private var eventLock = 0.0
    private var policeHeat = 0.0
    private var heatLevel = 0
    private var waterTick = 0.0
    private var hurtCount = 0
    private var eventFree: Bool { elapsed >= eventLock }
    private func lockEvents(_ seconds: Double) { eventLock = max(eventLock, elapsed + seconds) }
    /// Filas previas con las señales laterales de obras antes de las flechas.
    private let closePre = 2
    private var landmarkFire: CGFloat = 1
    private var fireDoused = false
    private var lastRowTruck = false
    /// Coche de policía que persigue al jugador todo el rato (solo visual, no choca ni cuenta como tráfico).
    private let chaser = SKSpriteNode(color: .clear, size: CGSize(width: 10, height: 10))
    private var chaserOn = false
    private var chaserGap: CGFloat = 2.3
    private var chaserNear = 0.0
    private var chaserLane = 1
    private var chaserVariant = 0
    private var deathReason = "Fin del viaje"
    // Policía: aviso por no cambiar de carril y órdenes de arrimarse al arcén
    private var sameLaneTime = 0.0
    private var lastTargetLane = 1
    private var nudgeWarned = false
    private var orderIn = 40.0
    private var orderTimer = 0.0
    private var orderLane = 4
    private var slowmo = 0.0
    private var lastSlowmo = -10.0
    var ghostTrack: [Float] = []
    var plate = ""
    var seedOverride: UInt64?
    var challengeTarget = 0
    var onAction: ((Int) -> Void)?
    private var duckTime = 0.0
    private var duckCooldown = 0.0
    private var tollSlow = 0.0
    private var tollFactor: CGFloat = 1
    private var worksRows = 0
    private var rowsSinceSpecial = 0
    private var bossDue = false
    private var bossesBeaten = 0
    private var ducksDone = 0
    private var bestCombo = 0
    private var tunnelAnnounced = false
    private var lucky: Double { car.ability == .lucky ? 1.4 : 1 }
    private var ghostRec: [Float] = []
    private var ghostAcc = 0.0
    private var ghostNode: SKSpriteNode?
    private var lastPowers: [PowerStatus] = []
    var magnetBonus = 0.0
    var turboBonus = 0.0
    var bonusLives = 0
    private var magnetDuration: Double { (9 + magnetBonus) * lucky }
    private var turboDuration: Double { (5 + turboBonus) * lucky }
    private var maxLives: Int { car.lives + bonusLives }
    private var doubleDuration: Double { 10 * lucky }
    private var shadow: SKShapeNode!
    private var airborne = false
    private var airBig = false
    private var airElapsed = 0.0
    private var airDuration = 0.62
    private var flightCars = 0
    private var jumpCooldown = 0.0
    private let streakNode = SKNode()
    private var streaks: [SKSpriteNode] = []
    private var textureCache: [String: SKTexture] = [:]

    private var targetLane = 1
    private var currentLane = 1
    private var lives = 3
    private var invulnerable = 0.0
    private var score = 0.0
    private var combo = 0
    private var comboTimer = 0.0
    private var exits = 0
    private var nearMisses = 0
    private var coinsEarned = 0

    private var exitBottom: CGFloat = 0
    private var exitTop: CGFloat = 0
    private var exitOpen = false
    private var exitNumber = 3
    /// 1 = carril de salida a la derecha, -1 = a la izquierda (ocupa el carril 0).
    private var exitSide = 1
    /// La salida lleva a una gasolinera: repara una vida.
    private var exitStation = false
    /// Hora punta: tiempo restante con puntos x2.
    private var rushTime = 0.0
    /// Arcén abierto como carril adicional: segundos restantes.
    private var extraR = 0.0  // arcén derecho abierto como carril 4
    private var extraL = 0.0  // arcén izquierdo abierto como carril -1
    private var extraWarned = false
    /// Vehículos prioritarios: cuenta atrás, vehículo actual, su carril y pitido de aviso.
    private var priorityIn = 18.0
    private var priorityVehicle: Vehicle?
    private var priorityLane = -1
    private var priorityBeep = 0.0
    private var landmark = 0
    private var landmarkY: CGFloat = 0
    private var landmarkSide = 1

    private var hudAcc = 0.0
    private var lastScore = -1
    private var lastKmh = -1
    private var engine: EngineSound?

    // Entrada táctil / ratón
    private var pressActive = false
    private var pressMoved = false
    private var pressStart = CGPoint.zero
    private var pressAnchorX: CGFloat = 0
    private var pressAnchorY: CGFloat = 0

    // MARK: - Ciclo de vida

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) no está implementado")
    }

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        computeMetrics()

        addChild(world)
        addChild(fx)
        fx.zPosition = 100
        world.addChild(vehiclesNode)
        vehiclesNode.zPosition = 5
        world.addChild(streakNode)
        streakNode.zPosition = 4

        lives = maxLives
        baseSeed = seedOverride ?? (mode == .daily ? DailyRoute.seed() : UInt64.random(in: 1...UInt64.max))

        beginStage(0)
        buildPlayer()
        buildStreaks()

        GamepadInput.shared.onMove = { [weak self] delta in self?.requestMove(delta) }
        GamepadInput.shared.start()
        if soundOn {
            let profiles = ["relampago": 1, "cometa": 1, "furgo": 2, "taxi": 2, "deportivo": 3, "blindado": 4, "excavadora": 4]
            let sound = EngineSound(profile: profiles[car.id] ?? 0)
            sound.start()
            engine = sound
        }

        running = true
        emit(.lives(lives))
        emit(.score(0))
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard isSetUp, size.width > 0, size.height > 0, size != oldSize else { return }
        computeMetrics()
        buildBackground()
        applyWeather()
        player.size = vehicleSize(car.kind)
        player.position = CGPoint(x: laneX(targetLane), y: playerY)
        for v in vehicles {
            v.node.size = vehicleSize(v.kind)
            v.node.position.x = laneX(v.laneIndex)
        }
        for c in coins {
            c.node.size = CGSize(width: laneW * 0.42, height: laneW * 0.42)
            c.node.position.x = laneX(c.lane)
        }
        for h in hazards {
            h.node.position.x = laneX(h.lane) + h.dx
        }
        buildStreaks()
    }

    /// La llama la interfaz al salir de la partida.
    func stopGame() {
        running = false
        engine?.stop()
        engine = nil
        GamepadInput.shared.stop()
        removeAllActions()
    }

    func muteEngine(_ muted: Bool) {
        engine?.setMuted(muted)
    }

    private func emit(_ event: SceneEvent) {
        onEvent?(event)
    }

    // MARK: - Construcción

    private func texture(_ key: String, make: () -> CGImage?) -> SKTexture {
        if let cached = textureCache[key] { return cached }
        let tex: SKTexture
        if let image = make() {
            tex = SKTexture(cgImage: image)
        } else {
            tex = SKTexture()
        }
        textureCache[key] = tex
        return tex
    }

    private func buildBackground() {
        bgNode.removeFromParent()
        let bg = SKNode()
        bg.zPosition = -10
        world.addChild(bg)
        bgNode = bg

        let style = currentStyle
        backgroundColor = style.grass.sk

        let grass = SKSpriteNode(color: style.grass.sk, size: size)
        grass.anchorPoint = .zero
        bg.addChild(grass)

        let road = SKSpriteNode(color: style.asphalt.sk, size: CGSize(width: laneW * 4, height: size.height))
        road.anchorPoint = .zero
        road.position = CGPoint(x: roadLeft, y: 0)
        road.zPosition = 1
        bg.addChild(road)

        // Granulado y huellas de neumático (mosaico que se desplaza con la carretera)
        let tileSize = CGSize(width: (laneW * 4).rounded(), height: size.height.rounded())
        let asphaltTex = texture("asphalt-\(stage % StageStyle.all.count)-\(Int(size.width))x\(Int(size.height))") {
            TextureFactory.asphaltImage(size: tileSize, laneW: laneW, lanes: 4,
                                        base: style.asphalt, seed: UInt64(77 + stage))
        }
        roadTexTile = tileSize.height
        let tiles = SKNode()
        tiles.zPosition = 1.5
        for k in 0..<2 {
            let t = SKSpriteNode(texture: asphaltTex, size: tileSize)
            t.anchorPoint = .zero
            t.position = CGPoint(x: roadLeft, y: CGFloat(k) * tileSize.height)
            tiles.addChild(t)
        }
        bg.addChild(tiles)
        roadTexContainer = tiles

        let shoulder = SKSpriteNode(color: style.asphalt.shade(1.45).sk, size: CGSize(width: laneW, height: size.height))
        shoulder.anchorPoint = .zero
        shoulder.position = CGPoint(x: roadLeft + laneW * 4, y: 0)
        shoulder.zPosition = 1
        bg.addChild(shoulder)

        // Líneas continuas
        let lineW = 4 * unit
        let lineXs: [CGFloat] = [
            roadLeft - lineW / 2,
            roadLeft + laneW * 4 - lineW / 2,
            roadLeft + laneW * 5 - lineW / 2
        ]
        for x in lineXs {
            let line = SKSpriteNode(color: SKColor(white: 1, alpha: 0.9), size: CGSize(width: lineW, height: size.height))
            line.anchorPoint = .zero
            line.position = CGPoint(x: x, y: 0)
            line.zPosition = 2
            bg.addChild(line)
        }

        // Líneas discontinuas (se desplazan como un solo bloque y se reciclan)
        dashPeriod = laneW * 1.4
        let dashLen = laneW * 0.55
        let dashes = SKNode()
        dashes.zPosition = 2
        let dashRows = Int(ceil(size.height / dashPeriod)) + 2
        for sep in 1...3 {
            for k in 0..<dashRows {
                let d = SKSpriteNode(color: SKColor(white: 1, alpha: 0.78), size: CGSize(width: 3 * unit, height: dashLen))
                d.anchorPoint = CGPoint(x: 0.5, y: 0)
                d.position = CGPoint(x: roadLeft + laneW * CGFloat(sep), y: CGFloat(k) * dashPeriod)
                dashes.addChild(d)
            }
        }

        // Bordillos rojiblancos a ambos lados de la calzada
        let curbW = 5 * unit
        let curbColors = [SKColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1), SKColor(white: 0.95, alpha: 1)]
        for k in 0..<dashRows {
            for (i, col) in curbColors.enumerated() {
                for left in [true, false] {
                    let x = left ? roadLeft - lineW - curbW : roadLeft + laneW * 5 + lineW / 2
                    let b = SKSpriteNode(color: col, size: CGSize(width: curbW, height: dashPeriod / 2))
                    b.anchorPoint = .zero
                    b.position = CGPoint(x: x, y: CGFloat(k) * dashPeriod + CGFloat(i) * dashPeriod / 2)
                    dashes.addChild(b)
                }
            }
        }
        bg.addChild(dashes)
        dashContainer = dashes

        // Árboles a los lados
        decoPeriod = max(size.height * 0.8, 480 * unit)
        let treeTex = texture("tree-\(stage % StageStyle.all.count)") {
            TextureFactory.treeImage(color: style.deco)
        }
        var drng = SplitMix64(seed: 99 &+ UInt64(stage))
        var spots: [(left: Bool, y: CGFloat, r: CGFloat, off: CGFloat)] = []
        for i in 0..<6 {
            for side in [true, false] {
                let jitter = CGFloat(Double.random(in: 0..<1, using: &drng))
                let radius = (14 + CGFloat(Double.random(in: 0..<1, using: &drng)) * 16) * unit
                let off = CGFloat(Double.random(in: 0..<1, using: &drng))
                spots.append((left: side, y: (CGFloat(i) + jitter) / 6 * decoPeriod, r: radius, off: off))
            }
        }
        let decoRows = Int(ceil(size.height / decoPeriod)) + 2
        let roadRight = roadLeft + laneW * 5
        let deco = SKNode()
        deco.zPosition = 1
        for rep in 0..<decoRows {
            for s in spots {
                let room = (s.left ? roadLeft : size.width - roadRight) - 14 * unit - 2 * s.r
                let free = max(0, room)
                let x: CGFloat = s.left
                    ? roadLeft - 8 * unit - s.r - free * s.off
                    : roadRight + 8 * unit + s.r + free * s.off
                let tree = SKSpriteNode(texture: treeTex, size: CGSize(width: s.r * 2, height: s.r * 2))
                tree.position = CGPoint(x: x, y: s.y + CGFloat(rep) * decoPeriod)
                deco.addChild(tree)
            }
        }
        bg.addChild(deco)
        decoContainer = deco
    }

    private func buildPlayer() {
        player?.removeFromParent()
        let sz = vehicleSize(car.kind)
        let tex = texture("player-\(car.id)") {
            TextureFactory.vehicleImage(size: sz, body: car.body, accent: car.accent, kind: car.kind)
        }
        let node = SKSpriteNode(texture: tex, size: sz)
        node.position = CGPoint(x: laneX(targetLane), y: playerY)
        node.zPosition = 10
        world.addChild(node)
        player = node

        shadow?.removeFromParent()
        let sh = SKShapeNode(ellipseOf: CGSize(width: sz.width * 0.95, height: sz.height * 0.95))
        sh.fillColor = SKColor(white: 0, alpha: 0.28)
        sh.strokeColor = SKColor.clear
        sh.zPosition = 9
        sh.alpha = 0
        world.addChild(sh)
        shadow = sh

        ghostNode?.removeFromParent()
        ghostNode = nil
        if !ghostTrack.isEmpty {
            let g = SKSpriteNode(texture: tex, size: sz)
            g.alpha = 0.32
            g.zPosition = 9.5
            g.isHidden = true
            world.addChild(g)
            ghostNode = g
        }

        exhaust?.removeFromParent()
        let ex = SKEmitterNode()
        ex.particleTexture = texture("glow") { TextureFactory.glowImage() }
        ex.particleBirthRate = 0
        ex.particleLifetime = 0.22
        ex.particleLifetimeRange = 0.08
        ex.particleScale = 0.10
        ex.particleScaleSpeed = 0.35
        ex.particleAlpha = 0.20
        ex.particleAlphaSpeed = -0.8
        ex.particleColor = SKColor(white: 0.85, alpha: 1)
        ex.particleColorBlendFactor = 1
        ex.emissionAngle = -CGFloat.pi / 2
        ex.particleSpeed = 0
        ex.particlePositionRange = CGVector(dx: sz.width * 0.5, dy: 0)
        ex.zPosition = 8
        ex.targetNode = world
        world.addChild(ex)
        exhaust = ex
    }

    private func applyWeather() {
        weatherNode?.removeFromParent()
        beamNode = nil
        let node = SKNode()
        node.zPosition = 10

        switch weather {
        case .clear:
            break
        case .night:
            let dark = SKSpriteNode(color: SKColor(red: 0.01, green: 0.02, blue: 0.08, alpha: 0.38), size: size)
            dark.anchorPoint = .zero
            node.addChild(dark)
            let glow = texture("glow") { TextureFactory.glowImage() }
            let beam = SKSpriteNode(texture: glow, size: CGSize(width: laneW * 3.2, height: laneW * 5.2))
            beam.blendMode = .add
            beam.zPosition = 1
            beam.position = CGPoint(x: laneX(targetLane), y: playerY + laneW * 2.4)
            node.addChild(beam)
            beamNode = beam
        case .rain:
            let tint = SKSpriteNode(color: SKColor(red: 0.05, green: 0.08, blue: 0.14, alpha: 0.16), size: size)
            tint.anchorPoint = .zero
            node.addChild(tint)
            let rain = SKEmitterNode()
            rain.particleTexture = texture("drop") { TextureFactory.dropImage() }
            rain.particleBirthRate = 260
            rain.particleLifetime = 0.8
            rain.particleLifetimeRange = 0.2
            rain.particlePositionRange = CGVector(dx: size.width * 1.2, dy: 0)
            rain.position = CGPoint(x: size.width / 2, y: size.height + 30)
            rain.emissionAngle = -CGFloat.pi / 2
            rain.particleSpeed = 1300 * unit
            rain.particleSpeedRange = 200
            rain.particleAlpha = 0.35
            rain.particleColor = SKColor.white
            rain.particleColorBlendFactor = 1
            rain.zPosition = 1
            rain.advanceSimulationTime(1)
            node.addChild(rain)
        case .fog:
            let fog = SKSpriteNode(texture: texture("fog") { TextureFactory.fadeImage() }, size: size)
            fog.anchorPoint = .zero
            node.addChild(fog)
        }

        fx.addChild(node)
        weatherNode = node
        emit(.weather(weather))
    }

    // MARK: - Tramos

    private func beginStage(_ s: Int) {
        stage = s
        stageTime = 0
        rng = SplitMix64(seed: baseSeed &+ UInt64(s) &* 0x9E37_79B9_7F4A_7C15)
        stageDuration = min(55, 28 + Double(s) * 3)
        closing = CGFloat(0.42 + min(0.20, Double(s) * 0.025))
        weather = s == 0 ? .clear : (Weather.allCases.randomElement(using: &rng) ?? .clear)
        rowProgress = 0
        rowThreshold = 0
        rowGrace = 1.0
        worksRows = 0
        closedLane = nil
        closeRows = 0
        tunnelAnnounced = false
        bossDue = (s + 1) % 5 == 0
        prevFree = [0, 1, 2, 3]
        buildBackground()
        applyWeather()
        emit(.stage(s + 1, currentStyle.name))
    }

    private func nextStage() {
        for v in vehicles {
            v.node.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
        }
        vehicles.removeAll()
        engine?.stopSiren()
        emit(.siren(nil))
        landmark = 0
        priorityVehicle = nil
        priorityLane = -1
        priorityIn = Double.random(in: 10...16)
        chaserOn = false
        chaserVariant = Int.random(in: 0..<2)
        chaserNear = 0
        deathReason = "Fin del viaje"
        sameLaneTime = 0
        nudgeWarned = false
        orderIn = Double.random(in: 30...45)
        orderTimer = 0
        for c in coins {
            c.node.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
        }
        coins.removeAll()
        for h in hazards {
            h.node.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
        }
        hazards.removeAll()
        for pk in pickups {
            pk.node.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
        }
        pickups.removeAll()
        targetLane = 1
        if lives < maxLives {
            lives += 1
            emit(.lives(lives))
            emit(.banner("Tramo superado: +1 vida", .good))
            engine?.play(.exit)
        }
        flash(color: SKColor.white, alpha: 0.5)
        beginStage(stage + 1)
        rowGrace = 1.6
        let title = "Tramo \(stage + 1) · \(currentStyle.name)"
        run(SKAction.sequence([
            SKAction.wait(forDuration: 1.3),
            SKAction.run { [weak self] in self?.emit(.banner(title, .info)) }
        ]))
    }

    // MARK: - Bucle principal

    override func update(_ currentTime: TimeInterval) {
        if lastTime == 0 { lastTime = currentTime }
        var dt = currentTime - lastTime
        lastTime = currentTime
        dt = min(max(dt, 0), 1.0 / 20.0)
        guard isSetUp, running, !isPaused, dt > 0 else { return }
        var sim = dt
        if slowmo > 0 {
            slowmo = max(0, slowmo - dt)
            sim = dt * 0.45
        }
        step(sim)
        onFrame?()
    }

    private func easeOut(_ x: Double) -> Double {
        1 - (1 - x) * (1 - x)
    }

    private func targetSpeed() -> CGFloat {
        CGFloat((380 + min(520, elapsed * 3.0) + Double(stage) * 25)) * unit * (1 + turboBoost) * tollFactor
    }

    private func scrollWorld() {
        dashContainer.position.y = -(distance.truncatingRemainder(dividingBy: dashPeriod))
        roadTexContainer.position.y = -(distance.truncatingRemainder(dividingBy: roadTexTile))
        decoContainer.position.y = -(distance.truncatingRemainder(dividingBy: decoPeriod))
    }

    private func step(_ dt: Double) {
        let cdt = CGFloat(dt)

        if dying {
            launch = max(0, launch - dt * 1.4)
            roadSpeed = targetSpeed() * CGFloat(easeOut(launch))
            distance += roadSpeed * cdt
            scrollWorld()
            for v in vehicles { v.node.position.y -= roadSpeed * closing * cdt }
            dyingTimer -= dt
            if dyingTimer <= 0 { finish() }
            return
        }

        elapsed += dt
        stageTime += dt
        let scoreBefore = score
        tickPowers(dt)
        launch = min(1, launch + dt / 1.6)
        roadSpeed = targetSpeed() * CGFloat(easeOut(launch))
        distance += roadSpeed * cdt
        score += Double(roadSpeed / unit) * dt * 0.03
        scrollWorld()

        movePlayer(cdt)
        recordGhost(dt)
        updateAir(dt)
        if !airborne { player.yScale = duckTime > 0 ? 0.8 : 1 }
        updateStreaks(cdt)

        let rel = roadSpeed * closing * cdt
        for v in vehicles { v.node.position.y -= rel }
        priorityLogic(dt, rel)
        mergeOutOfClosedLane()
        updateChaser(dt)
        updateBikes(dt)
        updateCoins(rel, cdt)
        updatePickups(rel)
        sinceRamp += dt
        hazardLogic(rel)

        spawnLogic(rel, dt)
        exitLogic(cdt)
        collisions(dt)
        updateTrafficSound()
        comboLogic(dt)

        if doubleTime > 0 || rushTime > 0 { score += max(0, score - scoreBefore) }
        engine?.setIntensity(Double(roadSpeed / unit) / 950)
        hudTick(dt)
    }

    private func movePlayer(_ dt: CGFloat) {
        let tx = laneX(targetLane)
        let dx = tx - player.position.x
        let slip: CGFloat = slipTime > 0 ? 0.3 : 1
        player.position.x += dx * min(1, dt * CGFloat(14 * car.handling) * slip)
        player.zRotation = max(-0.28, min(0.28, -dx / laneW * 0.3))
            + (slipTime > 0 ? CGFloat(sin(elapsed * 17)) * 0.2 : 0)
        let l = Int(((player.position.x - roadLeft) / laneW).rounded(.down))
        currentLane = max(-1, min(4, l))
        beamNode?.position = CGPoint(x: player.position.x, y: playerY + laneW * 2.4)
        exhaust?.position = CGPoint(x: player.position.x, y: player.position.y - player.size.height * 0.5)
        exhaust?.particleSpeed = roadSpeed * 0.85
        exhaust?.particleBirthRate = airborne ? 0 : min(70, roadSpeed / unit / 9)
    }

    /// Graba la posición lateral cada 0,1 s y mueve el fantasma de la mejor ruta del día.
    private func recordGhost(_ dt: Double) {
        ghostAcc += dt
        if ghostAcc >= 0.1 {
            ghostAcc -= 0.1
            if ghostRec.count < 3000 {
                let lane = Float((player.position.x - roadLeft) / laneW)
                ghostRec.append((lane * 100).rounded() / 100)
            }
        }
        if let g = ghostNode {
            if let x = ghostX() {
                g.isHidden = false
                g.position = CGPoint(x: x, y: playerY)
            } else {
                g.isHidden = true
            }
        }
    }

    fileprivate func ghostX() -> CGFloat? {
        guard !ghostTrack.isEmpty else { return nil }
        let f = elapsed / 0.1
        let i = Int(f)
        guard i >= 0, i < ghostTrack.count else { return nil }
        let a = CGFloat(ghostTrack[i])
        let b = CGFloat(ghostTrack[min(ghostTrack.count - 1, i + 1)])
        let t = CGFloat(f - Double(i))
        return roadLeft + laneW * (a + (b - a) * t)
    }

    private func comboLogic(_ dt: Double) {
        if combo > bestCombo { bestCombo = combo }
        guard combo > 0 else { return }
        comboTimer -= dt
        if comboTimer <= 0 {
            combo = 0
            emit(.combo(0, 0))
        }
    }

    private func hudTick(_ dt: Double) {
        hudAcc += dt
        guard hudAcc >= 0.1 else { return }
        hudAcc = 0
        publishPowers()
        if inTunnel && !tunnelAnnounced {
            tunnelAnnounced = true
            lockEvents(10)
            emit(.banner("Túnel", .info))
        }
        engine?.setMusicLevel(min(1, Double(combo) / 8 + (turboTime > 0 ? 0.5 : 0)))

        let s = Int(score)
        if s != lastScore {
            lastScore = s
            emit(.score(s))
        }
        let kmh = Int(roadSpeed / unit / 950 * 240)
        if kmh != lastKmh {
            lastKmh = kmh
            emit(.speed(kmh))
        }
        if combo > 0 {
            emit(.combo(combo, max(0, comboTimer / 4)))
        }
        if let ex = exitNode {
            let remaining = ex.position.y + exitBottom - playerY
            let meters = remaining > 0 ? max(10, Int(remaining / unit / 2 / 10) * 10) : 0
            emit(.exitDistance(meters))
        }
    }

    // MARK: - Tráfico

    private func spawnLogic(_ rel: CGFloat, _ dt: Double) {
        rowGrace = max(0, rowGrace - dt)
        if rowGrace <= 0 && launch > 0.6 {
            rowProgress += rel
            if rowProgress >= rowThreshold {
                rowProgress = 0
                spawnRow()
            }
        }
        if exitNode == nil && stageTime >= stageDuration {
            spawnExit()
        }
    }

    /// Crea una fila de coches dejando siempre al menos un hueco alcanzable
    /// desde la fila anterior (a lo sumo un carril de distancia).
    private func spawnRow() {
        let level = stage
        // Más tráfico: filas más juntas y casi siempre dos coches por fila.
        var gap = max(laneW * 2.9, (330 - CGFloat(min(level, 10)) * 16) * unit)
        if rushTime > 0 { gap = max(laneW * 2.6, gap * 0.78) }
        if priorityVehicle != nil { gap *= 1.5 }
        gap = max(gap, 0.5 * roadSpeed * closing)
        rowThreshold = gap

        let maxBlocked = min(3, 2 + level / 3)
        let roll = Double.random(in: 0..<1, using: &rng)
        var blockedCount = 1
        if roll > 0.30 { blockedCount = 2 }
        if maxBlocked >= 3 && roll > 0.75 { blockedCount = 3 }

        if closeRows > 0 {
            closeRows -= 1
            if closeRows == 0 {
                if let edge = closedLane {
                    // Señales de fin de obras y de carril abierto, en el margen de la calzada.
                    let outerSide: CGFloat = edge == 0 ? -1 : 1
                    placeHazard(kind: .signEnd, lane: edge, gap: gap, offset: -gap / 2, dx: outerSide * laneW * 2.3)
                    placeHazard(kind: edge == 0 ? .signOpenL : .signOpenR, lane: edge, gap: gap, offset: gap * 1.1, dx: outerSide * laneW * 2.3)
                }
                closedLane = nil
                emit(.banner("Carril reabierto", .good))
            }
        }
        // En una salida por la izquierda el carril 0 queda libre de tráfico.
        let closedNow: Int = (exitNode != nil && exitSide < 0) ? 0 : (closedLane ?? -1)
        // Con un vehículo prioritario en camino, su carril queda libre y hay menos tráfico.
        let prioNow: Int = priorityVehicle != nil ? priorityLane : -1
        // Con el arcén abierto hay un carril más por el que repartir el tráfico.
        var lanePool: [Int] = [0, 1, 2, 3]
        if extraR > 3 { lanePool.append(4) }
        if extraL > 3 { lanePool.insert(-1, at: 0) }
        var order: [Int] = lanePool.filter { $0 != closedNow && $0 != prioNow }
        order.shuffle(using: &rng)
        if closedNow >= 0 || worksRows > 0 { blockedCount = min(blockedCount, 1) }
        blockedCount = min(blockedCount, order.count - 1)
        var blocked = Set(order.prefix(blockedCount))
        var free: Set<Int> = Set(order).subtracting(blocked)

        let reachable = free.contains { lane in prevFree.contains { abs($0 - lane) <= 1 } }
        if !reachable {
            // Desbloquear un carril que estaba libre en la fila anterior
            let ordered = blocked.sorted()
            if let pick = ordered.first(where: { prevFree.contains($0) }) ?? ordered.first {
                blocked.remove(pick)
                free.insert(pick)
            }
        }
        prevFree = free

        let truckChance = min(0.22, 0.06 + 0.02 * Double(level))
        let bikeChance = min(0.16, 0.05 + 0.015 * Double(level))
        let bossNow = bossDue && stageTime > 6
        var bossPlaced = false
        var truckThisRow = false
        for lane in blocked.sorted() {
            let kindRoll = Double.random(in: 0..<1, using: &rng)
            let bikeRoll = Double.random(in: 0..<1, using: &rng)
            var kind: VehicleKind
            if kindRoll < truckChance {
                kind = .truck
            } else if kindRoll < truckChance + 0.18 {
                kind = .van
            } else if bikeRoll < bikeChance {
                kind = .bike
            } else {
                kind = .car
            }
            // Como mucho un camión por fila y nunca en dos filas seguidas.
            if kind == .truck && (truckThisRow || lastRowTruck) { kind = .van }
            if kind == .truck { truckThisRow = true }
            if bossNow && !bossPlaced {
                kind = .boss
                bossPlaced = true
            }
            let jitter = CGFloat(Double.random(in: -0.08...0.08, using: &rng)) * gap
            let sz = vehicleSize(kind)
            let y = size.height + sz.height / 2 + 20 * unit + jitter
            addVehicle(kind: kind, lane: lane, y: y)
        }
        lastRowTruck = truckThisRow || bossPlaced
        if let closed = closedLane {
            // Desvío en diagonal: los conos van de la banda exterior al borde del carril contiguo,
            // con un panel de chevrones al inicio, como en las obras de las autopistas españolas.
            let outer: CGFloat = closed == 0 ? -1 : 1
            let done = closeTotal - 1 - closeRows
            if done < closePre {
                // Señalización previa en el margen: peligro obras y panel azul de carril cerrado.
                if done == 0 {
                    placeHazard(kind: .signWorks, lane: closed, gap: gap, offset: -gap / 2, dx: outer * laneW * 2.3)
                } else {
                    placeHazard(kind: closed == 0 ? .signCloseL : .signCloseR, lane: closed, gap: gap, offset: -gap / 2, dx: outer * laneW * 2.3)
                }
            }
            if done >= closePre {
            // Línea continua amarilla provisional entre el carril cortado y el contiguo.
            placeHazard(kind: .workLine, lane: closed, gap: gap, offset: -gap / 2, dx: -outer * laneW / 2)
            let idx = done - closePre
            if idx < closeArrows {
                // Zona de aviso: de 3 a 5 filas de flechas por las que se puede pasar, con el panel en la primera.
                if idx == 0 {
                    placeHazard(kind: closed == 0 ? .panelR : .panelL, lane: closed, gap: gap, offset: laneW * 0.9)
                }
                placeHazard(kind: closed == 0 ? .arrowR : .arrowL, lane: closed, gap: gap, offset: -laneW * 0.4)
            } else {
                // Tres conos sueltos por fila, en línea diagonal y siempre dentro del carril cortado.
                let taperRows = max(1, closeTotal - closePre - closeArrows)
                let t = idx - closeArrows
                let steps = max(1, taperRows - 1)
                for j in 0..<3 {
                    let p = min(1, max(0, (CGFloat(t) + CGFloat(j) / 3) / CGFloat(steps)))
                    placeHazard(kind: .cones, lane: closed, gap: gap,
                                offset: (CGFloat(j) - 1) * gap / 3, dx: outer * laneW * (0.3 - 0.6 * p))
                }
            }
            }
        }
        // Y sobre el arcén cuando el carril adicional está a punto de cerrarse.
        if extraR > 0 && extraR <= 9 {
            placeHazard(kind: .arrowL, lane: 4, gap: gap, offset: -laneW * 1.0)
        }
        if extraL > 0 && extraL <= 9 {
            placeHazard(kind: .arrowR, lane: -1, gap: gap, offset: -laneW * 1.0)
        }
        let coinLane = spawnCoins(in: free, baseY: size.height + laneW * 1.4 + 20 * unit)

        var hazardLane: Int?
        let hazardChance = min(0.55, 0.30 + 0.03 * Double(level))
        let hazardRoll = Double.random(in: 0..<1, using: &rng)
        // Nunca se tapa el único carril libre ni el paso de unas obras con un obstáculo.
        if free.count >= 2 && worksRows == 0 && hazardRoll < hazardChance {
            let lanes = free.sorted().filter { $0 != coinLane }
            hazardLane = spawnHazard(lanes: lanes, gap: gap)
        }

        // Se consumen siempre los mismos números aleatorios, pierda vidas o no el
        // jugador, para que la ruta diaria sea idéntica para todos.
        rowsSincePower += 1
        let pRoll = Double.random(in: 0..<1, using: &rng)
        let pLane = Double.random(in: 0..<1, using: &rng)
        let pKind = Double.random(in: 0..<1, using: &rng)
        let pRepair = Double.random(in: 0..<1, using: &rng)
        let lost = max(0, maxLives - lives)
        let needRows = lost >= 2 ? 2 : (lost > 0 ? 4 : 7)
        let chance = lost >= 2 ? 0.6 : (lost > 0 ? 0.32 : 0.22)
        if rowsSincePower >= needRows && pRoll < chance {
            let lanes = free.sorted().filter { $0 != coinLane && $0 != hazardLane }
            let wantsRepair = lost > 0 && pRepair < (lost >= 2 ? 0.92 : 0.45)
            if spawnPickup(lanes: lanes, baseY: size.height + laneW * 1.4 + 20 * unit,
                           laneRoll: pLane, kindRoll: pKind, repair: wantsRepair) {
                rowsSincePower = 0
            }
        }

        if bossPlaced {
            bossDue = false
            // La fila siguiente espera a que el jefe haya entrado entero.
            rowProgress = -(vehicleSize(.boss).height + laneW * 1.2 - gap)
            emit(.banner("¡Jefe de tramo!", .bad))
        }

        // Eventos especiales. Se consumen siempre los mismos números aleatorios.
        rowsSinceSpecial += 1
        let sRoll = Double.random(in: 0..<1, using: &rng)
        let sLane = Double.random(in: 0..<1, using: &rng)
        if worksRows > 0 {
            worksRows -= 1
            let open = free.sorted()
            if open.count > 1 {
                let pass = open[min(open.count - 1, Int(sLane * Double(open.count)))]
                for lane in open where lane != pass && lane != coinLane && lane != hazardLane {
                    placeHazard(kind: .cones, lane: lane, gap: gap)
                }
            }
        } else if rowsSinceSpecial >= 5 {
            if sRoll >= 0.28 && sRoll < 0.34 && level >= 1 && rowsSinceSpecial >= 12 && closedLane == nil && exitNode == nil {
                startClosure(preferred: sLane < 0.5 ? 0 : 3, rows: 6)
            }
            let lanes = free.sorted().filter { $0 != coinLane && $0 != hazardLane }
            if sRoll >= 0.10 && sRoll < 0.20 && !lanes.isEmpty {
                placeHazard(kind: .toll, lane: lanes[min(lanes.count - 1, Int(sLane * Double(lanes.count)))], gap: gap)
                rowsSinceSpecial = 0
            } else if sRoll >= 0.20 && sRoll < 0.28 && level >= 2 && rowsSinceSpecial >= 12 && closedLane == nil && exitNode == nil {
                startClosure(preferred: sLane < 0.5 ? 0 : 3, rows: 4)
            } else if sRoll >= 0.40 && sRoll < 0.46 && level >= 1 && extraR <= 0 && extraL <= 0 {
                openExtraLane(12, left: sLane < 0.5)
                rowsSinceSpecial = 0
            } else if sRoll >= 0.34 && sRoll < 0.40 && level >= 1 && rushTime <= 0 && exitNode == nil {
                rushTime = 12
                openExtraLane(12, left: sLane < 0.5)
                rowsSinceSpecial = 0
                emit(.banner("Hora punta: tráfico denso, puntos x2", .good))
            }
        }
    }

    private func addVehicle(kind: VehicleKind, lane: Int, y: CGFloat) {
        let idx = Int.random(in: 0..<CarCatalog.traffic.count, using: &rng)
        let colors = CarCatalog.traffic[idx]
        let sz = vehicleSize(kind)
        clearUnder(lane: lane, y: y, halfHeight: sz.height / 2)
        // Se conserva el sorteo para no alterar la ruta diaria; las ambulancias ya solo son prioritarias.
        _ = Double.random(in: 0..<1, using: &rng)
        let emergency = false  // las luces de emergencia solo las llevan los vehículos prioritarios
        // Algunos coches del tráfico son taxis (el sorteo se hace siempre para no alterar la ruta diaria).
        let taxiDraw = Double.random(in: 0..<1, using: &rng)
        let taxi = kind == .car && taxiDraw < 0.10
        var bodyColor = taxi ? RGB(0.97, 0.78, 0.10) : colors.0
        var accentColor = taxi ? RGB(0.07, 0.07, 0.08) : colors.1
        if kind == .boss {
            bodyColor = RGB(0.62, 0.10, 0.12)
            accentColor = RGB(0.98, 0.78, 0.10)
        }
        let tex = texture("v-\(kind.rawValue)-\(taxi ? "taxi" : (kind == .boss ? "boss" : String(idx)))") {
            TextureFactory.vehicleImage(size: sz, body: bodyColor, accent: accentColor, kind: kind)
        }
        let node = SKSpriteNode(texture: tex, size: sz)
        node.position = CGPoint(x: laneX(lane), y: y)
        vehiclesNode.addChild(node)
        let vehicle = Vehicle(node: node, kind: kind, laneIndex: lane)
        vehicle.body = colors.0
        vehicle.accent = colors.1
        vehicle.emergency = emergency
        vehicle.taxi = taxi
        vehicle.style = taxi ? 0 : [0, 0, 1, 1, 1, 2, 2, 3, 4].randomElement() ?? 0
        vehicle.body = bodyColor
        vehicle.accent = accentColor
        if kind == .bike {
            let doSwerve = Double.random(in: 0..<1, using: &rng) < 0.75
            let dirRoll = Double.random(in: 0..<1, using: &rng)
            if doSwerve {
                var dir = dirRoll < 0.5 ? -1 : 1
                if lane == 0 { dir = 1 } else if lane == 3 { dir = -1 }
                vehicle.swerveDir = dir
            }
        }
        vehicles.append(vehicle)
    }

    // MARK: - Vehículos prioritarios

    /// De vez en cuando llega por detrás una ambulancia, un coche de policía o un camión de
    /// bomberos por el carril del jugador: hay que apartarse. El resto del tráfico se aparta también.
    private func priorityLogic(_ dt: Double, _ rel: CGFloat) {
        if landmark != 0 {
            landmarkY -= rel
            if landmarkY < -laneW * 14 { landmark = 0 }
        }
        for t in vehicles where t.thief && !t.hit {
            t.node.position.y += rel * 0.6
            t.erratic -= dt
            if t.erratic <= 0 && !t.swerving {
                t.erratic = Double.random(in: 0.9...1.7)
                let dir = Bool.random() ? 1 : -1
                for d in [dir, -dir] {
                    let to = t.laneIndex + d
                    if trafficLaneOK(to), laneIsClear(to, around: t.node.position.y, half: t.node.size.height / 2, except: t) {
                        t.swerving = true
                        t.swerveTo = to
                        break
                    }
                }
            }
        }
        guard let pv = priorityVehicle else {
            // La cuenta atrás corre siempre; el vehículo solo sale con la vía despejada y en mitad del tramo.
            priorityIn -= dt
            guard priorityIn <= 0, eventFree, exitNode == nil, closedLane == nil, launch > 0.9, !dying, !airborne,
                  stageTime > 4, stageTime < stageDuration - 9 else { return }
            spawnPriority()
            lockEvents(12)
            return
        }
        let p = player.position
        if pv.node.parent == nil || pv.node.position.y - pv.node.size.height / 2 > size.height + 40
            || (pv.parked && pv.node.position.y < -laneW * 10) {
            pv.node.removeFromParent()
            vehicles.removeAll { $0 === pv }
            engine?.stopSiren()
            emit(.siren(nil))
            priorityVehicle = nil
            priorityLane = -1
            priorityIn = Double.random(in: 14...24)
            return
        }
        // Los bomberos se salen de la carretera junto al incendio y apagan el fuego con las mangueras.
        let pp = pv.node.position
        let wantLandmark = pv.service == 2 ? 1 : (pv.service == 0 ? 2 : 3)
        if !pv.parked && landmark == wantLandmark && !pv.hit
            && pp.y > p.y + player.size.height && pp.y > landmarkY - laneW * 7 && pp.y < landmarkY - laneW * 2 {
            let tx = laneX(landmarkSide > 0 ? 5 : -2)
            let lo = min(pp.x, tx) - laneW * 0.9, hi = max(pp.x, tx) + laneW * 0.9
            let clear = !vehicles.contains { o in
                o !== pv && !o.hit && o.node.position.x > lo && o.node.position.x < hi
                    && abs(o.node.position.y - pp.y) < laneW * 5
            }
            if clear {
                pv.parked = true
                pv.parkT = 0
                engine?.stopSiren()
                emit(.siren(nil))
                let arrival = ["¡La ambulancia llega al hospital!", "¡Policía en la comisaría!", "¡Bomberos en el incendio!"][pv.service]
                floatText(arrival, at: CGPoint(x: p.x, y: p.y + player.size.height * 2),
                          color: SKColor(red: 1, green: 0.55, blue: 0.2, alpha: 1), fontSize: 20)
            }
        }
        if pv.parked {
            pv.parkT += dt
            let b = CGFloat(min(1, pv.parkT / 1.2))
            let tx = laneX(landmarkSide > 0 ? 5 : -2)
            pv.node.position.x += (tx - pv.node.position.x) * min(1, CGFloat(dt) * 1.4)
            let ty = landmarkY - laneW * 2.0
            pv.node.position.y += -rel * b + rel * 1.45 * (1 - b) + (ty - pv.node.position.y) * min(1, CGFloat(dt) * 1.5) * b
            if pv.service == 2 && pv.parkT > 1.5 && landmarkFire > 0 {
                landmarkFire = max(0, landmarkFire - CGFloat(dt) / 6)
                waterTick -= dt
                if waterTick <= 0 {
                    waterTick = 0.85
                    engine?.play(.water)
                }
            }
            if pv.service != 2 && pv.parkT > 2.5 && !fireDoused {
                // Ambulancia: el paciente ingresa; policía: el sospechoso queda detenido.
                fireDoused = true
                score += 100
                coinsEarned += 20
                if pv.service == 1 {
                    // El ladrón queda detenido: el coche que huía desaparece y baja la alerta policial.
                    for t in vehicles where t.thief { t.node.removeFromParent() }
                    vehicles.removeAll { $0.thief }
                    policeHeat = 0
                    emit(.banner("Comisaría: la policía te deja en paz un rato", .good))
                }
                floatText(pv.service == 0 ? "¡Paciente ingresado! +100" : "¡Sospechoso detenido! +100",
                          at: CGPoint(x: p.x, y: p.y + player.size.height * 2),
                          color: SKColor(red: 0.45, green: 0.85, blue: 1, alpha: 1), fontSize: 20)
            }
            if pv.service == 2 && landmarkFire <= 0 && !fireDoused {
                fireDoused = true
                score += 100
                coinsEarned += 20
                floatText("¡Incendio apagado! +100", at: CGPoint(x: p.x, y: p.y + player.size.height * 2),
                          color: SKColor(red: 0.45, green: 0.85, blue: 1, alpha: 1), fontSize: 20)
            }
            return
        }
        pv.node.position.y += rel * 1.45
        // La sirena suena más fuerte cuanto más cerca está, con efecto Doppler al pasar.
        let dist = (pv.node.position.y - p.y) / laneW
        engine?.updateSiren(volume: 1 - min(1, abs(Double(dist)) / 22), doppler: dist < 0 ? 1.07 : 0.93)
        priorityBeep -= dt
        if priorityBeep <= 0 && dist < 0 {
            // La vibración se acelera según se acerca.
            priorityBeep = max(0.22, min(0.9, Double(-dist) * 0.07))
            haptic(heavy: dist > -4)
        }
        if !pv.moved && !pv.hit && pv.node.position.y - pv.node.size.height / 2 > p.y + player.size.height / 2 {
            pv.moved = true
            score += 150
            combo += 1
            comboTimer = 4
            emit(.combo(combo, 1))
            floatText("¡Paso libre! +150", at: CGPoint(x: p.x, y: p.y + player.size.height),
                      color: SKColor(red: 0.45, green: 0.85, blue: 1, alpha: 1), fontSize: 22)
            engine?.play(.coin)
        }
    }

    /// Abre el arcén como carril adicional durante unos segundos para aliviar el tráfico.
    private func openExtraLane(_ seconds: Double, left leftWanted: Bool) {
        guard exitNode == nil, stageTime < stageDuration - 10, !inTunnel else { return }
        // Nunca se abre el arcén del lado donde hay un carril cortado.
        var left = leftWanted
        if left && closedLane == 0 { left = false }
        if !left && closedLane == 3 { left = true }
        if left {
            if extraL <= 0 { emit(.banner("Arcén izquierdo abierto: carril adicional", .good)) }
            extraL = max(extraL, seconds)
        } else {
            if extraR <= 0 { emit(.banner("Arcén derecho abierto: carril adicional", .good)) }
            extraR = max(extraR, seconds)
        }
        extraWarned = false
    }

    /// Corta un carril lateral por obras y abre el arcén del lado contrario
    /// (si se corta la izquierda se abre el arcén derecho, y a la inversa).
    @discardableResult
    private func startClosure(preferred: Int, rows: Int) -> Bool {
        guard closedLane == nil, exitNode == nil, !inTunnel, priorityVehicle == nil, eventFree,
              stageTime > 3, stageTime < stageDuration - 16 else { return false }
        // No se corta el lado donde ya hay un arcén abierto o donde está el jugador en él.
        func allowed(_ e: Int) -> Bool {
            e == 0 ? (extraL <= 0 && targetLane >= 0 && currentLane >= 0)
                   : (extraR <= 0 && targetLane <= 3 && currentLane <= 3)
        }
        let other = preferred == 0 ? 3 : 0
        let edge: Int
        if allowed(preferred) { edge = preferred } else if allowed(other) { edge = other } else { return false }
        closedLane = edge
        // La primera fila solo lleva el panel y las flechas; los conos empiezan en la siguiente.
        closeArrows = 3 + (rows + stage) % 3
        lockEvents(14)
        closeRows = rows + closePre + closeArrows
        closeTotal = rows + closePre + closeArrows
        rowsSinceSpecial = 0
        // Los coches que ya iban por ese carril se incorporan al contiguo.
        let into = edge == 0 ? 1 : 2
        for o in vehicles where o.laneIndex == edge && !o.hit && !o.swerving && !o.priority && !o.thief
            && o.kind != .boss && o.node.position.y > player.position.y + laneW * 2 {
            if laneIsClear(into, around: o.node.position.y, half: o.node.size.height / 2, except: o) {
                o.swerving = true
                o.swerveTo = into
                o.didSwerve = true
                o.swerveSpeed = 0.7
            }
        }
        // Monedas, potenciadores y obstáculos que había por delante en ese carril desaparecen.
        let py = player.position.y
        for c in coins where c.lane == edge && c.node.position.y > py { c.node.removeFromParent() }
        coins.removeAll { $0.node.parent == nil && !$0.taken }
        for pk in pickups where pk.lane == edge && pk.node.position.y > py { pk.node.removeFromParent() }
        pickups.removeAll { $0.node.parent == nil }
        for h in hazards where h.lane == edge && h.node.position.y > py { h.node.removeFromParent() }
        hazards.removeAll { $0.node.parent == nil }
        openExtraLane(Double(rows) * 2.2 + 6, left: edge == 3)
        emit(.banner("Obras: se cierra el carril \(edge == 0 ? "izquierdo" : "derecho")", .info))
        return true
    }

    private func spawnPriority() {
        let service = Int.random(in: 0..<3)
        // Mossos: patrulla SUV (Seguretat Ciutadana), SUV de Trànsit, furgón blanco, furgón azul y moto.
        let variant = service == 1 ? Int.random(in: 0..<6) : 0
        let policeKinds: [VehicleKind] = [.car, .car, .van, .van, .bike, .bike]
        let kind: VehicleKind = service == 0 ? .van : (service == 1 ? policeKinds[variant] : .truck)
        // Ambulancia amarillo-verdosa con franjas verdes, coche patrulla blanco y azul, camión de bomberos rojo.
        var bodies = [RGB(0.84, 0.94, 0.20), RGB(0.96, 0.97, 0.98), RGB(0.78, 0.08, 0.09)]
        let accents = [RGB(0.05, 0.52, 0.34), RGB(0.08, 0.14, 0.45), RGB(0.97, 0.80, 0.15)]
        if service == 1 && variant == 3 { bodies[1] = RGB(0.07, 0.13, 0.30) }
        if service == 1 && variant == 4 { bodies[1] = RGB(0.97, 0.80, 0.10) }
        let lane = min(3, max(0, targetLane))
        let sz = vehicleSize(kind)
        let tex = texture("v-\(kind.rawValue)-svc\(service)-\(variant)") {
            TextureFactory.vehicleImage(size: sz, body: bodies[service], accent: accents[service], kind: kind)
        }
        let node = SKSpriteNode(texture: tex, size: sz)
        node.position = CGPoint(x: laneX(lane), y: -sz.height / 2 - laneW * 9)
        vehiclesNode.addChild(node)
        let v = Vehicle(node: node, kind: kind, laneIndex: lane)
        v.body = bodies[service]
        v.accent = accents[service]
        v.emergency = true
        v.priority = true
        v.service = service
        v.variant = variant
        v.passed = true
        vehicles.append(v)
        priorityVehicle = v
        priorityLane = lane
        priorityBeep = 0

        // El tráfico que va por delante en ese carril se aparta hacia el arcén si puede.
        for o in vehicles where o !== v && !o.hit && !o.swerving && o.kind != .boss
            && o.laneIndex == lane && o.node.position.y > player.position.y {
            let preferred = lane <= 1 ? -1 : 1
            for dir in [preferred, -preferred] {
                let to = lane + dir
                if trafficLaneOK(to),
                   laneIsClear(to, around: o.node.position.y, half: o.node.size.height / 2, except: o) {
                    o.swerving = true
                    o.swerveTo = to
                    o.didSwerve = true
                    break
                }
            }
        }
        // Destino de la urgencia: edificio junto a la carretera (incendio, hospital, comisaría).
        landmark = service == 2 ? 1 : (service == 0 ? 2 : 3)
        landmarkY = size.height + laneW * 10
        landmarkSide = Bool.random() ? 1 : -1
        landmarkFire = 1
        fireDoused = false
        if service == 1 {
            // Un ladrón huye por delante: más lento que el tráfico y cambia de carril sin avisar.
            let ty = size.height + laneW * 2
            let taken = Set(vehicles.filter { abs($0.node.position.y - ty) < laneW * 3.5 }.map { $0.laneIndex })
            let options = [0, 1, 2, 3].filter { $0 != lane && !taken.contains($0) && trafficLaneOK($0) }
            if let tl = options.randomElement() {
                let tsz = vehicleSize(.car)
                let ttex = texture("v-car-thief") {
                    TextureFactory.vehicleImage(size: tsz, body: RGB(0.10, 0.10, 0.12), accent: RGB(0.80, 0.10, 0.10), kind: .car)
                }
                let tnode = SKSpriteNode(texture: ttex, size: tsz)
                tnode.position = CGPoint(x: laneX(tl), y: ty)
                vehiclesNode.addChild(tnode)
                let thief = Vehicle(node: tnode, kind: .car, laneIndex: tl)
                thief.body = RGB(0.10, 0.10, 0.12)
                thief.accent = RGB(0.80, 0.10, 0.10)
                thief.thief = true
                thief.erratic = 0.8
                vehicles.append(thief)
            }
        }
        let alerts = ["¡Ambulancia por detrás hacia el hospital! Apártate", "¡Policía persiguiendo a un ladrón! Apártate",
                      "¡Bomberos hacia un incendio! Apártate"]
        emit(.banner(alerts[service], .bad))
        openExtraLane(12, left: Bool.random())
        engine?.startSiren(service)
        emit(.siren(service))
        haptic(heavy: true)
    }

    /// Las motos avisan con los faros y se cuelan en el carril de al lado si está libre.
    private func updateBikes(_ dt: Double) {
        let p = player.position
        for v in vehicles where (v.kind == .bike || v.swerving) && !v.hit {
            let vp = v.node.position
            if v.swerveDir != 0 && !v.didSwerve && v.warn <= 0 && !v.swerving
                && vp.y - p.y < laneW * 7 && vp.y - p.y > laneW * 2.5 {
                v.warn = 1.1
            }
            if v.warn > 0 {
                v.warn -= dt
                if v.warn <= 0 {
                    let to = v.laneIndex + v.swerveDir
                    if trafficLaneOK(to), laneIsClear(to, around: vp.y, half: v.node.size.height / 2, except: v) {
                        v.swerving = true
                        v.swerveTo = to
                    }
                    v.didSwerve = true
                }
            }
            // Si el jugador se mete en el carril al que iba el coche, este vuelve al suyo.
            if v.swerving && v.swerveTo != v.laneIndex
                && (targetLane == v.swerveTo || currentLane == v.swerveTo)
                && abs(vp.y - p.y) < (v.node.size.height + player.size.height) / 2 + laneW * 2.5 {
                v.swerveTo = v.laneIndex
                v.swerveSpeed = 2.2
            }
            if v.swerving {
                let tx = laneX(v.swerveTo)
                let dx = tx - vp.x
                let stepX = laneW * CGFloat(dt) * CGFloat(v.swerveSpeed)
                if abs(dx) <= stepX {
                    v.node.position.x = tx
                    v.laneIndex = v.swerveTo
                    v.swerving = false
                    v.swerveSpeed = 2.2
                    v.node.zRotation = 0
                } else {
                    v.node.position.x += dx > 0 ? stepX : -stepX
                    let tilt: CGFloat = 0.25 * min(1, CGFloat(v.swerveSpeed) / 2.2)
                    v.node.zRotation = dx > 0 ? -tilt : tilt
                }
            }
        }
    }

    private func updateChaser(_ dt: Double) {
        guard running else { chaserOn = false; return }
        chaser.size = vehicleSize(.car)
        chaserNear = max(0, chaserNear - dt)
        // Normalmente va a cierta distancia; tras un aviso se acerca y al perder te embiste.
        let wantGap: CGFloat = dying ? 0.8 : (chaserNear > 0 ? 1.3 : 2.3 - 0.3 * CGFloat(heatLevel))
        chaserGap += (wantGap - chaserGap) * min(1, CGFloat(dt) * (dying ? 5 : 2.5))
        let backY = player.position.y - laneW * chaserGap + CGFloat(sin(elapsed * 1.1)) * laneW * 0.08
        if !chaserOn {
            chaserOn = true
            chaserLane = max(-1, min(4, currentLane))
            chaser.position = CGPoint(x: laneX(chaserLane), y: backY)
        }
        // Sigue al jugador carril a carril, pero solo entra en un carril si no hay ningún coche cerca.
        let want = max(-1, min(4, currentLane))
        func blocked(_ lane: Int) -> Bool {
            let band = chaser.size.height + laneW * 2.0
            for v in vehicles where !v.hit && v.node.parent != nil {
                let below = v.priority ? laneW * 6 : laneW * 2
                let dy = v.node.position.y - chaser.position.y
                let reach = (v.node.size.height + chaser.size.height) / 2
                if dy > reach + band * 0.5 || dy < -(reach + below) { continue }
                if abs(v.node.position.x - laneX(lane)) < laneW * 0.9 { return true }
            }
            return false
        }
        if want != chaserLane {
            let step = want > chaserLane ? 1 : -1
            if !blocked(chaserLane + step) { chaserLane += step }
        } else if blocked(chaserLane) {
            // Viene un coche por su carril: se mueve a uno libre de al lado.
            for d in [-1, 1] where chaserLane + d >= -1 && chaserLane + d <= 4 && !blocked(chaserLane + d) {
                chaserLane += d
                break
            }
        }
        let targetX = laneX(chaserLane)
        let follow: CGFloat = priorityVehicle != nil ? 5 : 3.2
        let dx = targetX - chaser.position.x
        chaser.position.x += dx * min(1, CGFloat(dt) * follow)
        chaser.position.y = backY
        chaser.zRotation = max(-0.25, min(0.25, -dx / laneW * 0.35))
        if !dying { updatePolice(dt) }
    }

    /// Reglas de la policía: te avisa si no cambias de carril, te ordena arrimarte al arcén y te multa.
    private func updatePolice(_ dt: Double) {
        if targetLane == lastTargetLane {
            sameLaneTime += dt
        } else {
            sameLaneTime = 0
            lastTargetLane = targetLane
            nudgeWarned = false
        }
        let calm = stage >= 1 && exitNode == nil && priorityVehicle == nil && launch > 0.9 && !airborne
        // Alerta policial: sube con multas y choques, baja conduciendo limpio.
        policeHeat = max(0, policeHeat - dt / 20)
        let level = min(2, Int(policeHeat))
        if level != heatLevel {
            if level > heatLevel { emit(.banner("Alerta policial: nivel \(level)", .bad)) }
            else if level == 0 { emit(.banner("Policía: se calma la alerta", .good)) }
            heatLevel = level
        }
        let warnAt = 12.0 - Double(heatLevel) * 2.5
        let pushAt = 16.0 - Double(heatLevel) * 3.5
        if calm && sameLaneTime > warnAt && !nudgeWarned {
            nudgeWarned = true
            chaserNear = 5
            emit(.banner("Policía: cambia de carril", .bad))
            engine?.play(.hornDouble)
        }
        if calm && sameLaneTime > pushAt {
            // Un toque por detrás te empuja al carril de al lado.
            let maxLane = (exitOpen || extraR > 0) ? 4 : 3
            let minLane = extraL > 0 ? -1 : 0
            var options: [Int] = []
            for d in [-1, 1] {
                let n = targetLane + d
                if n >= minLane && n <= maxLane && !laneClosedForPlayer(n) { options.append(n) }
            }
            if let n = options.randomElement() {
                targetLane = n
                lastTargetLane = n
                shake(0.5)
                haptic(heavy: true)
                engine?.play(.thud)
                floatText("¡Toque de la policía!", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                          color: SKColor(red: 0.5, green: 0.7, blue: 1, alpha: 1), fontSize: 20)
            }
            sameLaneTime = 0
            nudgeWarned = false
        }

        // Orden de arrimarse al arcén recién abierto
        orderIn -= dt
        if orderTimer > 0 {
            orderTimer -= dt
            if currentLane == orderLane && targetLane == orderLane {
                orderTimer = 0
                orderIn = Double.random(in: 45...70)
                coinsEarned += 30
                policeHeat = max(0, policeHeat - 0.6)
                emit(.banner("Policía: gracias, circule  +30 monedas", .good))
                engine?.play(.coin)
            } else if orderTimer <= 0 {
                orderIn = Double.random(in: 45...70)
                chaserNear = 4
                fine(20, "desobedecer a la policía")
            }
        } else if orderIn <= 0 {
            if calm && eventFree && closedLane == nil && !inTunnel && extraL <= 0 && extraR <= 0
                && stageTime > 5 && stageTime < stageDuration - 16 {
                openExtraLane(11, left: Bool.random())
                if extraL > 0 || extraR > 0 {
                    orderLane = extraL > 0 ? -1 : 4
                    orderTimer = 8
                    lockEvents(10)
                    chaserNear = 3
                    emit(.banner("Policía: arrímate al arcén \(orderLane == 4 ? "derecho" : "izquierdo")", .bad))
                    engine?.play(.hornDouble)
                } else {
                    orderIn = 8
                }
            } else {
                orderIn = 6
            }
        }
    }

    /// Multa de la policía: resta monedas ganadas.
    private func fine(_ coins: Int, _ reason: String) {
        let loss = min(coinsEarned, coins)
        coinsEarned -= loss
        policeHeat += 0.8
        emit(.banner("Multa por \(reason)  -\(loss) monedas", .bad))
        engine?.play(.hornDouble)
    }

    /// Choque mortal (vehículo de emergencia): se pierden todas las vidas, con o sin escudo.
    private func fatalCrash(_ reason: String) {
        guard !dying else { return }
        lives = 0
        combo = 0
        comboTimer = 0
        emit(.lives(0))
        emit(.combo(0, 0))
        haptic(heavy: true)
        engine?.play(.crash)
        shake()
        flash(color: Theme.danger.sk, alpha: 0.5)
        deathReason = reason
        startDying()
    }

    /// Los coches que aún van por el carril cortado, por delante del jugador, se incorporan al contiguo en cuanto hay hueco.
    private func mergeOutOfClosedLane() {
        guard let edge = closedLane else { return }
        let into = edge == 0 ? 1 : 2
        for o in vehicles where o.laneIndex == edge && !o.hit && !o.swerving && !o.priority && !o.thief
            && o.kind != .boss && o.node.position.y > player.position.y + laneW * 1.5 {
            if laneIsClear(into, around: o.node.position.y, half: o.node.size.height / 2, except: o) {
                o.swerving = true
                o.swerveTo = into
                o.didSwerve = true
                o.swerveSpeed = 0.7
                if o.node.position.y - player.position.y < laneW * 9 && Double.random(in: 0..<1) < 0.2 {
                    engine?.play(o.kind == .truck ? .hornTruck : .horn)
                }
            }
        }
    }

    /// Carriles por los que puede cambiarse un coche del tráfico (nunca el cortado ni el de salida).
    private func trafficLaneOK(_ to: Int) -> Bool {
        guard to >= 0, to <= 3, to != (closedLane ?? -1) else { return false }
        return !(exitNode != nil && exitSide < 0 && to == 0)
    }

    private func laneIsClear(_ lane: Int, around y: CGFloat, half: CGFloat, except me: Vehicle) -> Bool {
        for o in vehicles where o !== me && (o.laneIndex == lane || (o.swerving && o.swerveTo == lane)) {
            if abs(o.node.position.y - y) < half + o.node.size.height / 2 + laneW * 0.8 { return false }
        }
        // Ningún coche se cambia al carril donde está (o hacia donde va) el jugador: no debe quedarse sin salida.
        if (currentLane == lane || targetLane == lane)
            && abs(y - player.position.y) < half + player.size.height / 2 + laneW * 3 { return false }
        return true
    }

    // MARK: - Salidas

    private func spawnExit() {
        exitNumber = 2 + stage * 3 + Int.random(in: 0...2, using: &rng)
        let sideRoll = Double.random(in: 0..<1, using: &rng)
        exitSide = (sideRoll < 0.35 && stage >= 1) ? -1 : 1
        let stationRoll = Double.random(in: 0..<1, using: &rng)
        exitStation = stationRoll < 0.25 && stage >= 1
        closedLane = nil
        closeRows = 0
        extraR = 0
        extraL = 0
        if targetLane < 0 { targetLane = 0 }
        if targetLane > 3 && exitSide < 0 { targetLane = 3 }
        let left = exitSide < 0
        let style = currentStyle

        let node = SKNode()
        node.zPosition = 3
        node.position = CGPoint(x: 0, y: size.height + 40 * unit)
        exitBottom = 1000 * unit
        let length = 1300 * unit
        exitTop = exitBottom + length
        let laneLeft = left ? roadLeft : roadLeft + laneW * 4

        // Asfalto del carril de salida (tapa el arcén y su línea)
        let strip = SKSpriteNode(color: style.asphalt.sk, size: CGSize(width: laneW + 3 * unit, height: length))
        strip.anchorPoint = .zero
        strip.position = CGPoint(x: laneLeft - 3 * unit, y: exitBottom)
        node.addChild(strip)

        // Línea discontinua que separa el carril de salida
        let period = laneW * 1.4
        var y = exitBottom
        while y < exitTop - period * 0.5 {
            let d = SKSpriteNode(color: SKColor(white: 1, alpha: 0.85), size: CGSize(width: 3 * unit, height: laneW * 0.55))
            d.anchorPoint = CGPoint(x: 0.5, y: 0)
            d.position = CGPoint(x: left ? roadLeft + laneW : laneLeft, y: y)
            d.zPosition = 1
            node.addChild(d)
            y += period
        }

        // Chevrones
        let chevron = texture("chevron") { TextureFactory.chevronImage() }
        y = exitBottom + laneW * 0.8
        while y < exitTop - laneW {
            let c = SKSpriteNode(texture: chevron, size: CGSize(width: laneW * 0.5, height: laneW * 0.35))
            c.position = CGPoint(x: laneX(left ? 0 : 4), y: y)
            c.alpha = 0.85
            c.zPosition = 1
            node.addChild(c)
            y += laneW * 1.5
        }

        // Meta verde al final del carril
        let gate = SKSpriteNode(color: Theme.sign.sk, size: CGSize(width: laneW, height: 10 * unit))
        gate.anchorPoint = .zero
        gate.position = CGPoint(x: laneLeft, y: exitTop - 10 * unit)
        gate.zPosition = 1
        node.addChild(gate)

        node.addChild(makeExitSign())
        world.addChild(node)
        exitNode = node
        emit(.banner("\(exitStation ? "Gasolinera" : "Salida") \(exitNumber): carril \(left ? "izquierdo" : "derecho")", .info))
    }

    private func arrowPath(size s: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: s / 2))
        p.addLine(to: CGPoint(x: s * 0.45, y: -s * 0.05))
        p.addLine(to: CGPoint(x: s * 0.15, y: -s * 0.05))
        p.addLine(to: CGPoint(x: s * 0.15, y: -s / 2))
        p.addLine(to: CGPoint(x: -s * 0.15, y: -s / 2))
        p.addLine(to: CGPoint(x: -s * 0.15, y: -s * 0.05))
        p.addLine(to: CGPoint(x: -s * 0.45, y: -s * 0.05))
        p.closeSubpath()
        return p
    }

    /// Pórtico verde sobre la autopista (se dibuja por encima de los coches).
    private func makeExitSign() -> SKNode {
        let root = SKNode()
        root.zPosition = 17
        let roadW = laneW * 5

        let beam = SKSpriteNode(color: SKColor(white: 0.55, alpha: 0.9), size: CGSize(width: roadW + 24 * unit, height: 6 * unit))
        beam.position = CGPoint(x: roadLeft + roadW / 2, y: 0)
        root.addChild(beam)

        let postXs: [CGFloat] = [roadLeft - 12 * unit, roadLeft + roadW + 12 * unit]
        for x in postXs {
            let post = SKSpriteNode(color: SKColor(white: 0.35, alpha: 1), size: CGSize(width: 10 * unit, height: 16 * unit))
            post.position = CGPoint(x: x, y: 0)
            root.addChild(post)
        }

        let panelSize = CGSize(width: laneW * 3.1, height: laneW * 0.95)
        let left = exitSide < 0
        let cx = left ? roadLeft + laneW * 1.55 : roadLeft + laneW * 3.45
        let border = SKSpriteNode(color: SKColor.white, size: CGSize(width: panelSize.width + 6 * unit, height: panelSize.height + 6 * unit))
        border.position = CGPoint(x: cx, y: 0)
        border.zPosition = 1
        root.addChild(border)

        let panel = SKSpriteNode(color: Theme.sign.sk, size: panelSize)
        panel.position = CGPoint(x: cx, y: 0)
        panel.zPosition = 2
        root.addChild(panel)

        let label = SKLabelNode(fontNamed: "Helvetica-Bold")
        label.text = exitStation ? "GASOLINERA" : "SALIDA \(exitNumber)"
        label.fontSize = laneW * 0.30
        label.fontColor = SKColor.white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = CGPoint(x: left ? cx + laneW * 0.35 : cx - laneW * 0.35, y: 0)
        label.zPosition = 3
        root.addChild(label)

        let arrow = SKShapeNode(path: arrowPath(size: laneW * 0.5))
        arrow.fillColor = SKColor.white
        arrow.strokeColor = SKColor.clear
        arrow.position = CGPoint(x: left ? cx - panelSize.width / 2 + laneW * 0.45 : cx + panelSize.width / 2 - laneW * 0.45, y: 0)
        arrow.zPosition = 3
        root.addChild(arrow)

        return root
    }

    private func exitLogic(_ dt: CGFloat) {
        guard let ex = exitNode else {
            exitOpen = false
            return
        }
        ex.position.y -= roadSpeed * dt
        let bottomWorld = ex.position.y + exitBottom
        let topWorld = ex.position.y + exitTop
        exitOpen = exitSide > 0 && bottomWorld <= playerY + player.size.height * 0.5 && topWorld > playerY
        if topWorld <= playerY {
            resolveExit(success: currentLane == (exitSide > 0 ? 4 : 0))
        }
    }

    private func resolveExit(success: Bool) {
        exitNode?.removeFromParent()
        exitNode = nil
        exitOpen = false
        emit(.exitDistance(nil))

        if success {
            exits += 1
            let bonus = 500 + stage * 100
            score += Double(bonus)
            coinsEarned += 20 + stage * 5
            if exitStation {
                if lives < maxLives {
                    lives += 1
                    emit(.lives(lives))
                }
                coinsEarned += 15
                emit(.banner("Gasolinera: coche reparado  +\(bonus)", .good))
            } else {
                emit(.banner("Salida tomada  +\(bonus)", .good))
            }
            haptic(heavy: false)
            engine?.play(.exit)
            nextStage()
        } else {
            emit(.banner("Te pasaste la salida", .bad))
            stageTime = 0
            stageDuration = 14
            fine(15, "saltarte la salida")
            hurt()
        }
    }

    // MARK: - Colisiones y puntos

    /// Motor del vehículo más cercano (turismo, camión o moto), con efecto Doppler al pasar.
    private func updateTrafficSound() {
        guard running, !dying else { engine?.updateTraffic(kind: -1, volume: 0, doppler: 1); return }
        let p = player.position
        var best: Vehicle?
        var bestD = laneW * 8
        for v in vehicles where !v.priority && !v.hit && !v.thief {
            let dx = (v.node.position.x - p.x) * 1.6
            let dy = v.node.position.y - p.y
            let d = (dx * dx + dy * dy).squareRoot()
            if d < bestD { bestD = d; best = v }
        }
        guard let v = best else { engine?.updateTraffic(kind: -1, volume: 0, doppler: 1); return }
        let kind = (v.kind == .truck || v.kind == .boss) ? 1 : (v.kind == .bike ? 2 : 0)
        let near = 1 - bestD / (laneW * 8)
        engine?.updateTraffic(kind: kind, volume: Double(near * near), doppler: v.node.position.y < p.y ? 0.92 : 1.07)
    }

    private func collisions(_ dt: Double) {
        invulnerable = max(0, invulnerable - dt)
        let p = player.position
        let ps = player.size
        let pRect = CGRect(x: p.x - ps.width * 0.38, y: p.y - ps.height * 0.42,
                           width: ps.width * 0.76, height: ps.height * 0.84)

        var remaining: [Vehicle] = []
        for v in vehicles {
            let vp = v.node.position
            let vs = v.node.size

            if abs(vp.y - p.y) < (vs.height + ps.height) / 2 {
                let gap = abs(vp.x - p.x) - (vs.width + ps.width) / 2
                v.minGap = min(v.minGap, gap)
                // En un salto normal se pasa por encima de los coches, no de furgonetas,
                // camiones ni ambulancias.
                let clearsCar = airborne && !airBig && v.kind == .car && jumpFactor > 0.42
                if !v.hit && !v.jumped && !flyingHigh && (invulnerable <= 0 || turboTime > 0 || v.priority) {
                    let vRect = CGRect(x: vp.x - vs.width * 0.44, y: vp.y - vs.height * 0.46,
                                       width: vs.width * 0.88, height: vs.height * 0.92)
                    if pRect.intersects(vRect) {
                        if clearsCar {
                            v.jumped = true
                        } else if v.priority {
                            v.hit = true
                            deathReason = "¡Arrollado por una urgencia!"
                            floatText("¡Arrollado!", at: CGPoint(x: p.x, y: p.y + ps.height),
                                      color: SKColor(red: 1, green: 0.4, blue: 0.3, alpha: 1), fontSize: 22)
                            hurt()
                            if dying { return }
                            deathReason = "Fin del viaje"
                        } else if turboTime > 0 {
                            v.hit = true
                            smash(v)
                        } else {
                            v.hit = true
                            hurt()
                            if dying { return }
                        }
                    }
                }
            }

            // Solo se premia esquivar: hay que moverse o saltar al acercarse al coche.
            if !v.passed && vp.y > p.y - ps.height / 2 && vp.y - p.y < laneW * 5 {
                if v.watchLane < 0 {
                    v.watchLane = targetLane
                } else if targetLane != v.watchLane {
                    v.moved = true
                }
            }

            if !v.passed && vp.y + vs.height / 2 < p.y - ps.height / 2 {
                v.passed = true
                handlePass(v)
            }

            if vp.y + vs.height / 2 < -40 && !v.priority {
                v.node.removeFromParent()
            } else {
                remaining.append(v)
            }
        }
        vehicles = remaining
    }

    /// Adelantar siempre da puntos; esquivar da más cuanto más cerca, pero incluso
    /// pasar a dos carriles de distancia suma ("Esquive") y mantiene el combo.
    private func handlePass(_ v: Vehicle) {
        if v.thief && !v.hit {
            score += 100
            floatText("¡Ladrón esquivado! +100", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                      color: SKColor(red: 0.5, green: 0.7, blue: 1, alpha: 1), fontSize: 20)
        }
        if v.kind == .boss {
            guard !v.hit else { return }
            bossesBeaten += 1
            score += 400
            combo += 3
            comboTimer = 4
            emit(.combo(combo, 1))
            floatText("¡Jefe superado! +400", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                      color: SKColor(red: 1, green: 0.78, blue: 0.2, alpha: 1), fontSize: 26)
            emit(.banner("Jefe de tramo superado", .good))
            engine?.play(.exit)
            haptic(heavy: true)
            return
        }
        if airborne && airBig && v.minGap < 0 { flightCars += 1 }
        if v.jumped {
            score += 80
            combo += 1
            comboTimer = 4
            emit(.combo(combo, 1))
            floatText("¡Salto! +80", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                      color: SKColor(red: 0.45, green: 0.85, blue: 1, alpha: 1), fontSize: 22)
            engine?.play(.coin)
            return
        }
        // Pasar de largo sin esquivar (misma posición, carril de al lado) no da puntos.
        // Además, el movimiento tiene que ser relevante para ese coche: estar o acabar
        // a un carril de distancia como mucho. Cambiar de carril lejos de él no cuenta.
        guard v.moved,
              abs(targetLane - v.laneIndex) <= 1 || abs(v.watchLane - v.laneIndex) <= 1 else { return }
        score += 20
        guard !v.hit, v.minGap > -carW * 0.2 else { return }

        let gap = v.minGap
        // A veces el conductor protesta con la bocina cuando pasas muy cerca.
        if gap < carW * 0.15 && Double.random(in: 0..<1) < (v.taxi ? 0.6 : 0.22) {
            let honk: SoundEffect = v.kind == .truck ? .hornTruck : (v.taxi ? .hornDouble : (Bool.random() ? .horn : .hornDouble))
            engine?.play(honk)
        }
        let name: String
        let base: Int
        let color: SKColor
        let fontSize: CGFloat
        var isCloseCall = true
        if gap < carW * 0.3 {
            name = "¡Rozando!"
            if elapsed - lastSlowmo > 4 {
                slowmo = 0.35
                lastSlowmo = elapsed
            }
            base = 70
            color = SKColor(red: 1, green: 0.78, blue: 0.2, alpha: 1)
            fontSize = 26
        } else if gap < carW * 1.0 {
            name = "Cerca"
            base = 40
            color = SKColor.white
            fontSize = 22
        } else if gap < carW * 2.6 {
            name = "Esquive"
            base = 20
            color = SKColor(red: 0.55, green: 1, blue: 0.7, alpha: 1)
            fontSize = 18
            isCloseCall = false
        } else {
            return
        }

        combo += 1
        comboTimer = 4
        if isCloseCall { nearMisses += 1 }
        let multiplier = min(6.0, 1 + 0.35 * Double(combo - 1))
        let pts = Int(Double(base) * multiplier * car.comboBonus)
        score += Double(pts)
        floatText("\(name) +\(pts)",
                  at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                  color: color, fontSize: fontSize)
        if isCloseCall {
            haptic(heavy: false)
            engine?.play(.nearMiss)
        }
        emit(.combo(combo, 1))
    }

    /// Quita una vida (choque o salida perdida).
    private func hurt() {
        if shieldOn {
            shieldOn = false
            invulnerable = 1.0
            haptic(heavy: true)
            engine?.play(.thud)
            shake(0.6)
            flash(color: PowerKind.shield.color.sk, alpha: 0.35)
            emit(.banner("Escudo roto", .info))
            publishPowers(force: true)
            return
        }
        lives -= 1
        hurtCount += 1
        policeHeat += 0.4
        combo = 0
        comboTimer = 0
        invulnerable = 1.6
        launch = min(launch, 0.45)
        emit(.lives(max(0, lives)))
        emit(.combo(0, 0))
        haptic(heavy: true)
        engine?.play(.crash)
        shake()
        flash(color: Theme.danger.sk, alpha: 0.38)

        if lives <= 0 {
            deathReason = "¡Te han cogido!"
            startDying()
        } else {
            player.removeAction(forKey: "blink")
            let blink = SKAction.sequence([
                SKAction.fadeAlpha(to: 0.25, duration: 0.08),
                SKAction.fadeAlpha(to: 1, duration: 0.08)
            ])
            player.run(SKAction.repeat(blink, count: 10), withKey: "blink")
        }
    }

    private func startDying() {
        dying = true
        dyingTimer = 1.6
        slowmo = 1.2
        targetLane = currentLane
        airborne = false
        player.setScale(1)
        shadow.alpha = 0
        player.removeAction(forKey: "blink")
        player.alpha = 1
        player.run(SKAction.rotate(byAngle: 2.6, duration: 1.0))
        emit(.banner(deathReason, .bad))
        deathReason = "Fin del viaje"
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        running = false
        engine?.stop()
        engine = nil
        GamepadInput.shared.stop()
        emit(.score(Int(score)))

        var result = RunResult()
        result.score = Int(score)
        result.exits = exits
        result.nearMisses = nearMisses
        result.meters = Int(distance / unit / 2)
        result.coins = coinsEarned + Int(score) / 100
        result.mode = mode
        if mode == .daily { result.ghost = ghostRec }
        result.bosses = bossesBeaten
        result.ducks = ducksDone
        result.bestCombo = bestCombo
        result.seed = baseSeed
        result.challengeTarget = challengeTarget
        emit(.finished(result))
    }

    // MARK: - Saltos y obstáculos de suelo

    /// Volando alto (en una rampa) se pasa por encima de los coches.
    private var jumpFactor: Double {
        airborne ? sin(Double.pi * min(1, airElapsed / airDuration)) : 0
    }

    private var flyingHigh: Bool {
        guard airborne, airBig else { return false }
        return sin(Double.pi * min(1, airElapsed / airDuration)) > 0.08
    }

    /// Aceite o agua: el coche pierde agarre y, además, el derrape lo saca de su carril.
    private func skid(_ time: Double) {
        slipTime = time
        slipPushTime = 0.5
        slipPushDir = Bool.random() ? 1 : -1
        if targetLane <= 0 { slipPushDir = 1 }
        if targetLane >= 3 { slipPushDir = -1 }
    }

    /// Saltarse la cámara lenta de la muerte.
    func skipDeath() {
        guard dying else { return }
        dyingTimer = 0
        slowmo = 0
    }

    var isDying: Bool { dying }

    fileprivate var inTunnel: Bool {
        stage % 3 == 2 && stageTime > 9 && stageTime < 20 && exitNode == nil
    }

    private func startJump(big: Bool) {
        airborne = true
        airBig = big
        airElapsed = 0
        // El salto normal dura lo justo para pasar por encima de un coche
        // (más largo con poca velocidad, más corto cuando el tráfico va rápido).
        let rel = max(1, roadSpeed * closing)
        airDuration = (big ? 1.25 : min(1.4, max(0.7, Double(laneW * 2.3 / rel) / 0.72)))
            * (car.ability == .jumper ? 1.2 : 1)
        flightCars = 0
        engine?.play(.nearMiss)
        haptic(heavy: big)
        if big {
            floatText("¡Rampa!", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                      color: SKColor(red: 1, green: 0.78, blue: 0.2, alpha: 1), fontSize: 26)
        }
    }

    private func updateAir(_ dt: Double) {
        jumpCooldown = max(0, jumpCooldown - dt)
        guard airborne else { return }
        airElapsed += dt
        let t = min(1, airElapsed / airDuration)
        let h = CGFloat(sin(Double.pi * t))
        player.setScale(1 + h * (airBig ? 0.38 : 0.3))
        shadow.alpha = min(1, h * 2)
        shadow.position = CGPoint(x: player.position.x + 10 * unit * h, y: playerY - 10 * unit * h)
        if t >= 1 { land() }
    }

    private func land() {
        airborne = false
        player.setScale(1)
        shadow.alpha = 0
        jumpCooldown = 0.3
        guard airBig else { return }
        invulnerable = max(invulnerable, 0.6)
        let bonus = (120 + flightCars * 80) * (car.ability == .jumper ? 2 : 1)
        score += Double(bonus)
        let text = flightCars > 0 ? "¡Vuelo sobre \(flightCars)! +\(bonus)" : "¡Vuelo! +\(bonus)"
        floatText(text, at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                  color: SKColor(red: 0.45, green: 0.85, blue: 1, alpha: 1), fontSize: 26)
        haptic(heavy: true)
        engine?.play(.coin)
        shake(0.5)
    }

    /// Los obstáculos de suelo viajan con el tráfico y las monedas (mismo marco de
    /// referencia) y se colocan al generar cada fila, así nunca se solapan entre sí.
    private func hazardLogic(_ rel: CGFloat) {
        let p = player.position
        let ps = player.size
        var keep: [Hazard] = []
        for h in hazards {
            h.node.position.y -= rel
            let hp = h.node.position
            let hs = h.node.size
            if !h.done,
               abs(hp.y - p.y) < hs.height * 0.4 + ps.height * 0.4,
               abs(hp.x - p.x) < hs.width * 0.4 + ps.width * 0.4 {
                h.done = true
                hit(h)
            }
            if hp.y < -hs.height {
                h.node.removeFromParent()
            } else {
                keep.append(h)
            }
        }
        hazards = keep
    }

    /// Coloca un obstáculo de suelo a mitad de camino entre dos filas, en un carril
    /// libre que no sea el de las monedas de esta fila.
    @discardableResult
    private func spawnHazard(lanes: [Int], gap: CGFloat) -> Int? {
        guard !lanes.isEmpty else { return nil }
        let roll = Double.random(in: 0..<1, using: &rng)
        let kind: HazardKind
        if roll >= 0.80 && sinceRamp > 10 {
            kind = .ramp
            sinceRamp = 0
        } else if roll < 0.44 {
            kind = .pothole
        } else if roll < 0.60 {
            kind = .crack
        } else if roll < 0.74 {
            kind = .pothole
        } else if roll < 0.88 {
            kind = .oil
        } else {
            kind = .puddle
        }
        let lane = lanes[Int.random(in: 0..<lanes.count, using: &rng)]
        placeHazard(kind: kind, lane: lane, gap: gap)
        return lane
    }

    /// Crea el obstáculo de suelo a mitad de camino entre dos filas.
    private func placeHazard(kind: HazardKind, lane: Int, gap: CGFloat, offset: CGFloat = 0, dx: CGFloat = 0) {
        let sz: CGSize
        let tex: SKTexture
        switch kind {
        case .pothole:
            sz = CGSize(width: laneW * 0.62, height: laneW * 0.46)
            tex = texture("pothole") { TextureFactory.potholeImage() }
        case .crack:
            sz = CGSize(width: laneW * 0.92, height: laneW * 0.42)
            tex = texture("crack") { TextureFactory.crackImage() }
        case .ramp:
            sz = CGSize(width: laneW * 0.72, height: laneW * 1.0)
            tex = texture("ramp") { TextureFactory.rampImage() }
        case .cones:
            sz = CGSize(width: laneW * 0.26, height: laneW * 0.26)
            tex = texture("cones") { TextureFactory.conesImage() }
        case .oil:
            sz = CGSize(width: laneW * 0.92, height: laneW * 0.68)
            tex = texture("oil") { TextureFactory.oilImage() }
        case .puddle:
            sz = CGSize(width: laneW * 0.95, height: laneW * 0.72)
            tex = texture("puddle") { TextureFactory.puddleImage() }
        case .toll:
            sz = CGSize(width: laneW * 0.92, height: laneW * 0.69)
            tex = texture("toll") { TextureFactory.tollImage() }
        case .arrowL, .arrowR:
            sz = CGSize(width: laneW * 0.62, height: laneW * 0.93)
            let left = kind == .arrowL
            tex = texture(left ? "arrowL" : "arrowR") { TextureFactory.arrowImage(left: left) }
        case .panelL, .panelR:
            sz = CGSize(width: laneW * 0.9, height: laneW * 0.3)
            tex = texture("cones") { TextureFactory.conesImage() }
        case .workLine:
            sz = CGSize(width: laneW * 0.10, height: gap)
            tex = texture("workline") { TextureFactory.workLineImage() }
        case .signWorks, .signCloseL, .signCloseR, .signOpenL, .signOpenR, .signEnd:
            sz = CGSize(width: laneW * 0.4, height: laneW * 0.4)
            tex = texture("workline") { TextureFactory.workLineImage() }
        case .gantry:
            sz = CGSize(width: laneW * 4, height: laneW * 0.62)
            tex = texture("gantry") { TextureFactory.gantryImage() }
        }
        let node = SKSpriteNode(texture: tex, size: sz)
        let x = kind == .gantry ? roadLeft + laneW * 2 : laneX(lane) + dx
        node.position = CGPoint(x: x, y: size.height + 20 * unit + gap * 0.5 + sz.height / 2 + offset)
        node.zPosition = 0.2
        vehiclesNode.addChild(node)
        let hz = Hazard(node: node, kind: kind, lane: lane)
        hz.dx = dx
        hazards.append(hz)
    }

    /// Retira monedas y obstáculos de suelo que quedarían bajo un vehículo nuevo.
    private func clearUnder(lane: Int, y: CGFloat, halfHeight: CGFloat) {
        let margin = 10 * unit
        for h in hazards where h.lane == lane {
            if abs(h.node.position.y - y) < halfHeight + h.node.size.height / 2 + margin {
                h.node.removeFromParent()
            }
        }
        hazards.removeAll { $0.node.parent == nil }
        for c in coins where c.lane == lane {
            if abs(c.node.position.y - y) < halfHeight + c.node.size.height / 2 + margin {
                c.node.removeFromParent()
            }
        }
        coins.removeAll { $0.node.parent == nil && !$0.taken }
        for pk in pickups where pk.lane == lane {
            if abs(pk.node.position.y - y) < halfHeight + pk.node.size.height / 2 + margin {
                pk.node.removeFromParent()
            }
        }
        pickups.removeAll { $0.node.parent == nil }
    }

    private func hit(_ h: Hazard) {
        // Las flechas del suelo solo señalizan.
        if h.kind == .arrowL || h.kind == .arrowR || h.kind == .panelL || h.kind == .panelR || h.kind == .workLine
            || h.kind == .signWorks || h.kind == .signCloseL || h.kind == .signCloseR
            || h.kind == .signOpenL || h.kind == .signOpenR || h.kind == .signEnd { return }
        let at = CGPoint(x: player.position.x, y: player.position.y + player.size.height)
        // Las vallas y conos de obras no se saltan: son un carril cerrado de verdad.
        if airborne && h.kind != .cones {
            guard h.kind != .ramp else { return }
            score += 30
            floatText("¡Salto! +30", at: at, color: SKColor(red: 0.45, green: 0.85, blue: 1, alpha: 1), fontSize: 20)
            return
        }
        switch h.kind {
        case .pothole:
            launch = min(launch, 0.5)
            combo = 0
            comboTimer = 0
            emit(.combo(0, 0))
            shake(0.6)
            haptic(heavy: true)
            engine?.play(.thud)
            floatText("¡Bache!", at: at, color: SKColor(red: 1, green: 0.5, blue: 0.4, alpha: 1), fontSize: 20)
        case .crack:
            launch = min(launch, 0.78)
            shake(0.35)
            haptic(heavy: false)
            engine?.play(.thud)
            floatText("Grieta", at: at, color: SKColor(red: 1, green: 0.7, blue: 0.5, alpha: 1), fontSize: 18)
        case .toll:
            coinsEarned += 8
            tollSlow = 1.1
            engine?.play(.coin)
            haptic(heavy: false)
            floatText("Peaje +8 monedas", at: at, color: SKColor(red: 1, green: 0.85, blue: 0.2, alpha: 1), fontSize: 20)
        case .gantry, .arrowL, .arrowR, .panelL, .panelR, .workLine,
             .signWorks, .signCloseL, .signCloseR, .signOpenL, .signOpenR, .signEnd:
            break
        case .puddle:
            if car.ability == .heavy {
                floatText("¡Arrasado!", at: at, color: SKColor(red: 0.5, green: 0.8, blue: 1, alpha: 1), fontSize: 18)
                return
            }
            skid(1.1)
            shake(0.3)
            engine?.play(.thud)
            floatText("¡Aquaplaning!", at: at, color: SKColor(red: 0.5, green: 0.8, blue: 1, alpha: 1), fontSize: 20)
        case .oil:
            if car.ability == .heavy {
                floatText("¡Arrasado!", at: at, color: SKColor(red: 0.7, green: 0.55, blue: 0.95, alpha: 1), fontSize: 18)
                return
            }
            skid(1.4)
            shake(0.3)
            haptic(heavy: false)
            engine?.play(.thud)
            floatText("¡Aceite!", at: at, color: SKColor(red: 0.7, green: 0.55, blue: 0.95, alpha: 1), fontSize: 20)
        case .cones:
            if car.ability == .heavy {
                score += 40
                engine?.play(.thud)
                floatText("¡Arrasado! +40", at: at, color: SKColor(red: 1, green: 0.6, blue: 0.2, alpha: 1), fontSize: 20)
                return
            }
            // Los conos son una barrera: chocar quita una vida y te saca del carril cortado.
            if invulnerable > 0 { return }
            if h.lane == 0 { targetLane = 1 } else if h.lane == 3 { targetLane = 2 }
            floatText("¡Obras!", at: at, color: SKColor(red: 1, green: 0.6, blue: 0.2, alpha: 1), fontSize: 20)
            fine(10, "invadir un carril cortado")
            hurt()
        case .ramp:
            startJump(big: true)
        }
    }

    // MARK: - Potenciadores

    private func spawnPickup(lanes: [Int], baseY: CGFloat, laneRoll: Double, kindRoll: Double, repair: Bool) -> Bool {
        guard !lanes.isEmpty else { return false }
        let lane = lanes[min(lanes.count - 1, Int(laneRoll * Double(lanes.count)))]
        let kinds = PowerKind.allCases.filter { $0 != .repair }
        let kind = repair ? PowerKind.repair : kinds[min(kinds.count - 1, Int(kindRoll * Double(kinds.count)))]
        let tex = texture("power-\(kind.rawValue)") { TextureFactory.powerImage(kind) }
        let s = laneW * 0.72
        let node = SKSpriteNode(texture: tex, size: CGSize(width: s, height: s))
        node.position = CGPoint(x: laneX(lane), y: baseY)
        node.zPosition = 0.6
        node.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.12, duration: 0.5),
            SKAction.scale(to: 0.94, duration: 0.5)
        ])))
        vehiclesNode.addChild(node)
        pickups.append(Pickup(node: node, lane: lane, kind: kind))
        return true
    }

    private func updatePickups(_ rel: CGFloat) {
        let p = player.position
        var keep: [Pickup] = []
        for pk in pickups {
            pk.node.position.y -= rel
            let cp = pk.node.position
            if abs(cp.x - p.x) < carW * 0.85 && abs(cp.y - p.y) < player.size.height * 0.55 + pk.node.size.height * 0.5 {
                collect(pk.kind)
                pk.taken = true
                pk.node.removeFromParent()
                continue
            }
            if cp.y < -60 {
                pk.node.removeFromParent()
            } else {
                keep.append(pk)
            }
        }
        pickups = keep
    }

    private func collect(_ kind: PowerKind) {
        switch kind {
        case .magnet: magnetTime = magnetDuration
        case .shield: shieldOn = true
        case .turbo: turboTime = turboDuration
        case .double: doubleTime = doubleDuration
        case .repair:
            lives = min(maxLives, lives + 1)
            emit(.lives(lives))
        }
        if magnetTime > 0 && turboTime > 0 {
            emit(.banner("¡Combo de potenciadores! Monedas x2", .good))
        }
        engine?.play(.exit)
        haptic(heavy: false)
        flash(color: kind.color.sk, alpha: 0.25)
        emit(.banner(kind.title, .good))
        publishPowers(force: true)
    }

    private func tickPowers(_ dt: Double) {
        let hadTurbo = turboTime > 0
        slipTime = max(0, slipTime - dt)
        if slipPushTime > 0 {
            slipPushTime -= dt
            if slipPushTime <= 0 {
                let next = targetLane + slipPushDir
                if next >= (extraL > 0 ? -1 : 0) && next <= ((exitOpen || extraR > 0) ? 4 : 3) && !laneClosedForPlayer(next) {
                    targetLane = next
                    floatText("¡Derrape!", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                              color: SKColor(red: 1, green: 0.8, blue: 0.4, alpha: 1), fontSize: 20)
                }
            }
        }
        duckTime = max(0, duckTime - dt)
        duckCooldown = max(0, duckCooldown - dt)
        tollSlow = max(0, tollSlow - dt)
        let tollGoal: CGFloat = tollSlow > 0 ? 0.66 : 1
        tollFactor += (tollGoal - tollFactor) * min(1, CGFloat(dt) * 6)
        magnetTime = max(0, magnetTime - dt)
        turboTime = max(0, turboTime - dt)
        doubleTime = max(0, doubleTime - dt)
        if extraR > 0 || extraL > 0 {
            let before = min(extraR > 0 ? extraR : 99, extraL > 0 ? extraL : 99)
            extraR = max(0, extraR - dt)
            extraL = max(0, extraL - dt)
            if before <= 3 && !extraWarned {
                extraWarned = true
                emit(.banner("El carril adicional se cierra", .info))
            }
            if extraR <= 0 && targetLane > 3 && !exitOpen { targetLane = 3 }
            if extraL <= 0 && targetLane < 0 { targetLane = 0 }
        }
        if rushTime > 0 {
            rushTime -= dt
            if rushTime <= 0 { emit(.banner("Fin de la hora punta", .info)) }
        }
        if hadTurbo && turboTime == 0 {
            invulnerable = max(invulnerable, 1.0)
        }
        let goal: CGFloat = turboTime > 0 ? 0.32 : 0
        turboBoost += (goal - turboBoost) * min(1, CGFloat(dt) * 2.5)
    }

    private func currentPowers() -> [PowerStatus] {
        var list: [PowerStatus] = []
        if shieldOn { list.append(PowerStatus(kind: .shield, fraction: 1)) }
        if turboTime > 0 { list.append(PowerStatus(kind: .turbo, fraction: turboTime / turboDuration)) }
        if magnetTime > 0 { list.append(PowerStatus(kind: .magnet, fraction: magnetTime / magnetDuration)) }
        if doubleTime > 0 { list.append(PowerStatus(kind: .double, fraction: doubleTime / doubleDuration)) }
        return list
    }

    private func publishPowers(force: Bool = false) {
        let now = currentPowers()
        guard force || now != lastPowers else { return }
        lastPowers = now
        emit(.powers(now))
    }

    /// Con turbo se embiste el tráfico: el coche sale despedido y da puntos.
    private func smash(_ v: Vehicle) {
        score += 60
        let side: CGFloat = v.node.position.x < player.position.x ? -1 : 1
        floatText("¡Embestida! +60", at: CGPoint(x: v.node.position.x, y: v.node.position.y),
                  color: PowerKind.turbo.color.sk, fontSize: 22)
        haptic(heavy: true)
        engine?.play(.thud)
        shake(0.5)
        v.node.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: side * 140 * unit, y: 90 * unit, duration: 0.5),
                SKAction.rotate(byAngle: side * -2.2, duration: 0.5),
                SKAction.fadeOut(withDuration: 0.5)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    // MARK: - Monedas y velocidad

    /// Monedas en un carril libre de la fila: invitan a arriesgar.
    @discardableResult
    private func spawnCoins(in free: Set<Int>, baseY: CGFloat) -> Int? {
        guard Double.random(in: 0..<1, using: &rng) < 0.55,
              let lane = free.sorted().randomElement(using: &rng) else { return nil }
        let tex = texture("coin") { TextureFactory.coinImage() }
        let s = laneW * 0.42
        for i in -1...1 {
            let node = SKSpriteNode(texture: tex, size: CGSize(width: s, height: s))
            node.position = CGPoint(x: laneX(lane), y: baseY + CGFloat(i) * laneW * 0.6)
            node.zPosition = 0.5
            vehiclesNode.addChild(node)
            coins.append(Coin(node: node, lane: lane))
            let spin = SKAction.sequence([
                SKAction.scaleX(to: 0.3, duration: 0.45),
                SKAction.scaleX(to: 1, duration: 0.45)
            ])
            node.run(SKAction.sequence([
                SKAction.wait(forDuration: Double(i + 1) * 0.12),
                SKAction.repeatForever(spin)
            ]))
        }
        return lane
    }

    private func updateCoins(_ rel: CGFloat, _ dt: CGFloat) {
        let p = player.position
        let reach = player.size.height * 0.5
        var keep: [Coin] = []
        for c in coins {
            if c.taken { continue }
            c.node.position.y -= rel
            if magnetTime > 0 {
                let dx = p.x - c.node.position.x
                let dy = c.node.position.y - p.y
                if abs(dx) < laneW * 2.2 && dy > -laneW && dy < laneW * 7 {
                    c.node.position.x += dx * min(1, dt * 7)
                    c.node.position.y -= dy * min(1, dt * 3.2)
                }
            }
            let cp = c.node.position
            if abs(cp.x - p.x) < carW * 0.7 && abs(cp.y - p.y) < reach + c.node.size.height * 0.5 {
                c.taken = true
                c.node.removeAllActions()
                coinsEarned += 1
                score += (magnetTime > 0 && turboTime > 0) ? 50 : 25
                engine?.play(.coin)
                c.node.run(SKAction.sequence([
                    SKAction.group([
                        SKAction.scale(to: 1.6, duration: 0.15),
                        SKAction.fadeOut(withDuration: 0.15)
                    ]),
                    SKAction.removeFromParent()
                ]))
                continue
            }
            if cp.y < -40 {
                c.node.removeFromParent()
            } else {
                keep.append(c)
            }
        }
        coins = keep
    }

    /// Rayas de velocidad que aparecen cuando vas rápido.
    private func buildStreaks() {
        streakNode.removeAllChildren()
        streaks.removeAll()
        var r = SplitMix64(seed: 5)
        for _ in 0..<16 {
            let w = (1.5 + CGFloat(Double.random(in: 0..<1, using: &r)) * 1.5) * unit
            let h = (50 + CGFloat(Double.random(in: 0..<1, using: &r)) * 90) * unit
            let node = SKSpriteNode(color: SKColor(white: 1, alpha: 0.18), size: CGSize(width: w, height: h))
            let x = roadLeft + CGFloat(Double.random(in: 0..<1, using: &r)) * laneW * 5
            let y = CGFloat(Double.random(in: 0..<1, using: &r)) * size.height
            node.position = CGPoint(x: x, y: y)
            streakNode.addChild(node)
            streaks.append(node)
        }
    }

    private func updateStreaks(_ dt: CGFloat) {
        let k = max(0, min(1, (roadSpeed / unit - 420) / 420))
        streakNode.alpha = k
        guard k > 0.01 else { return }
        for n in streaks {
            n.position.y -= roadSpeed * 1.4 * dt
            if n.position.y < -n.size.height {
                n.position.y = size.height + n.size.height
            }
        }
    }

    // MARK: - Efectos

    private func haptic(heavy: Bool) {
        if hapticsOn { Haptics.impact(heavy: heavy) }
    }

    private func floatText(_ text: String, at point: CGPoint,
                           color: SKColor = SKColor.white, fontSize: CGFloat = 22) {
        onFloat?(text, point, color)
        let label = SKLabelNode(fontNamed: "Helvetica-Bold")
        label.text = text
        label.fontSize = fontSize * unit
        label.fontColor = color
        label.position = point
        label.zPosition = 30
        world.addChild(label)
        label.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: 0, y: 60 * unit, duration: 0.7),
                SKAction.fadeOut(withDuration: 0.7)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    private func flash(color: SKColor, alpha: CGFloat) {
        let overlay = SKSpriteNode(color: color, size: size)
        overlay.anchorPoint = .zero
        overlay.alpha = alpha
        overlay.zPosition = 50
        fx.addChild(overlay)
        overlay.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.35), SKAction.removeFromParent()]))
    }

    private func shake(_ strength: CGFloat = 1) {
        shakeKick = max(shakeKick, strength)
        world.removeAction(forKey: "shake")
        world.position = .zero
        var moves: [SKAction] = []
        for _ in 0..<6 {
            let dx = CGFloat.random(in: -7...7) * unit * strength
            let dy = CGFloat.random(in: -7...7) * unit * strength
            moves.append(SKAction.moveBy(x: dx, y: dy, duration: 0.035))
        }
        moves.append(SKAction.move(to: .zero, duration: 0.04))
        world.run(SKAction.sequence(moves), withKey: "shake")
    }

    // MARK: - Entrada

    /// Mueve un carril a la izquierda (-1) o a la derecha (+1).
    /// El carril está cortado si hay un corte activo o quedan conos/paneles de obras por delante en él.
    private func laneClosedForPlayer(_ lane: Int) -> Bool {
        // Solo bloquean los conos: las flechas y el panel se pueden pisar.
        for h in hazards where h.lane == lane && h.kind == .cones {
            let dy = h.node.position.y - player.position.y
            if dy > -laneW * 0.8 && dy < laneW * 1.8 { return true }
        }
        return false
    }

    func requestMove(_ delta: Int) {
        guard running, !finished, !dying, !isPaused else { return }
        let maxLane = (exitOpen || extraR > 0) ? 4 : 3
        let minLane = extraL > 0 ? -1 : 0
        let next = targetLane + delta
        guard next >= minLane, next <= maxLane else { return }
        // Un carril cortado por obras no se puede invadir.
        guard !laneClosedForPlayer(next) else {
            if hapticsOn { Haptics.selection() }
            floatText("Carril cortado", at: CGPoint(x: player.position.x, y: player.position.y + player.size.height),
                      color: SKColor(red: 1, green: 0.6, blue: 0.2, alpha: 1), fontSize: 18)
            return
        }
        targetLane = next
        onAction?(0)
        if hapticsOn { Haptics.selection() }
    }

    private func beginPress(at point: CGPoint) {
        pressActive = true
        pressMoved = false
        pressStart = point
        pressAnchorX = point.x
        pressAnchorY = point.y
    }

    private func dragPress(to point: CGPoint) {
        guard pressActive else { return }
        let dx = point.x - pressAnchorX
        if abs(dx) > laneW * 0.55 {
            pressMoved = true
            requestMove(dx > 0 ? 1 : -1)
            pressAnchorX = point.x
        }
    }

    private func endPress(at point: CGPoint) {
        guard pressActive else { return }
        pressActive = false
        let travelled = hypot(point.x - pressStart.x, point.y - pressStart.y)
        if !pressMoved && travelled < 14 {
            requestMove(point.x < size.width / 2 ? -1 : 1)
        }
    }

    #if os(macOS)
    override func mouseDown(with event: NSEvent) {
        beginPress(at: event.location(in: self))
    }

    override func mouseDragged(with event: NSEvent) {
        dragPress(to: event.location(in: self))
    }

    override func mouseUp(with event: NSEvent) {
        endPress(at: event.location(in: self))
    }
    #else
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        beginPress(at: t.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        dragPress(to: t.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        endPress(at: t.location(in: self))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressActive = false
    }
    #endif
}


// MARK: - Datos para la vista 3D

/// Fotografía del estado del juego que la vista 3D dibuja cada fotograma.
/// La simulación sigue siendo la de SpriteKit: aquí solo se lee.
struct Snapshot3D {
    struct Car {
        let id: ObjectIdentifier
        let x: CGFloat
        let y: CGFloat
        let w: CGFloat
        let l: CGFloat
        let kind: VehicleKind
        let body: RGB
        let accent: RGB
        let alpha: CGFloat
        let rot: CGFloat
        let emergency: Bool
        let flash: Bool
        let taxi: Bool
        let service: Int
        let variant: Int
        let style: Int
        let spray: Bool
        let crew: Bool
        /// Intermitente de las motos: -1 izquierda, 1 derecha, 0 apagado.
        let signal: Int
    }

    struct Spot {
        let id: ObjectIdentifier
        let x: CGFloat
        let y: CGFloat
        let w: CGFloat
        let h: CGFloat
        /// Suelo: 0 bache, 1 grieta, 2 rampa.
        let kind: Int
    }

    var laneW: CGFloat = 0
    var unit: CGFloat = 1
    var roadLeft: CGFloat = 0
    var playerX: CGFloat = 0
    var playerY: CGFloat = 0
    var yaw: CGFloat = 0
    var jump: CGFloat = 0
    var big = false
    var hidden = false
    var distance: CGFloat = 0
    var speed: CGFloat = 0
    var stage = 0
    var weather: Weather = .clear
    var style = StageStyle.all[0]
    var exitY: CGFloat?
    var exitBottom: CGFloat = 0
    var exitTop: CGFloat = 0
    var exitNumber = 0
    var exitSide = 1
    var exitStation = false
    var landmark = 0
    var landmarkY: CGFloat = 0
    var landmarkSide = 1
    var landmarkFire: CGFloat = 1
    var shoulderR = false
    var shoulderL = false
    var lives = 3
    var maxLives = 3
    var hurtCount = 0
    var cars: [Car] = []
    var coins: [Spot] = []
    var ground: [Spot] = []
    var pickups: [Spot] = []
    var ghostX: CGFloat?
    var duck: CGFloat = 0
    var tunnel = false
    var plate = ""
    var shield = false
    var turbo = false
    var magnet = false
    var landed = false
}

extension GameScene {
    func snapshot3D() -> Snapshot3D {
        var s = Snapshot3D()
        guard isSetUp, let player = player else { return s }
        s.laneW = laneW
        s.unit = unit
        s.roadLeft = roadLeft
        s.playerX = player.position.x
        s.playerY = playerY
        s.yaw = player.zRotation
        if airborne {
            s.jump = CGFloat(sin(Double.pi * min(1, airElapsed / airDuration)))
            s.big = airBig
        }
        s.hidden = invulnerable > 0 && Int(invulnerable * 12) % 2 == 0
        s.distance = distance
        s.speed = roadSpeed
        s.stage = stage
        s.weather = weather
        s.style = currentStyle
        if let ex = exitNode {
            s.exitY = ex.position.y
            s.exitBottom = exitBottom
            s.exitTop = exitTop
            s.exitNumber = exitNumber
            s.exitSide = exitSide
            s.exitStation = exitStation
        }
        s.landmark = landmark
        s.landmarkY = landmarkY
        s.landmarkSide = landmarkSide
        s.landmarkFire = landmarkFire
        s.shoulderR = extraR > 0
        s.shoulderL = extraL > 0
        s.lives = lives
        s.maxLives = maxLives
        s.hurtCount = hurtCount
        s.cars = vehicles.filter { $0.node.parent != nil }.map { v in
            Snapshot3D.Car(id: ObjectIdentifier(v), x: v.node.position.x, y: v.node.position.y,
                           w: v.node.size.width, l: v.node.size.height,
                           kind: v.kind, body: v.body, accent: v.accent,
                           alpha: v.node.alpha, rot: v.node.zRotation, emergency: v.emergency,
                           flash: v.warn > 0, taxi: v.taxi, service: v.service, variant: v.variant, style: v.style,
                                  spray: v.service == 2 && v.parked && v.parkT > 1 && landmarkFire > 0, crew: v.parked && v.parkT > 0.8, signal: v.warn > 0 ? v.swerveDir : 0)
        }
        if chaserOn {
            s.cars.append(Snapshot3D.Car(id: ObjectIdentifier(chaser), x: chaser.position.x, y: chaser.position.y,
                                         w: chaser.size.width, l: chaser.size.height, kind: .car,
                                         body: RGB(0.96, 0.97, 0.98), accent: RGB(0.08, 0.14, 0.45),
                                         alpha: 1, rot: chaser.zRotation, emergency: true, flash: false,
                                         taxi: false, service: 1, variant: chaserVariant, style: 2, spray: false, crew: false, signal: 0))
        }
        s.coins = coins.map { c in
            Snapshot3D.Spot(id: ObjectIdentifier(c), x: c.node.position.x, y: c.node.position.y,
                            w: c.node.size.width, h: c.node.size.height, kind: 0)
        }
        s.pickups = pickups.map { p in
            Snapshot3D.Spot(id: ObjectIdentifier(p), x: p.node.position.x, y: p.node.position.y,
                            w: p.node.size.width, h: p.node.size.height, kind: p.kind.rawValue)
        }
        s.ghostX = ghostX()
        s.duck = duckTime > 0 ? 1 : 0
        s.tunnel = inTunnel
        s.plate = plate
        s.shield = shieldOn
        s.turbo = turboTime > 0
        s.magnet = magnetTime > 0
        s.ground = hazards.map { h in
            let kind: Int
            switch h.kind {
            case .pothole: kind = 0
            case .crack: kind = 1
            case .ramp: kind = 2
            case .cones: kind = 3
            case .oil: kind = 4
            case .toll: kind = 5
            case .gantry: kind = 6
            case .puddle: kind = 7
            case .arrowL: kind = 8
            case .arrowR: kind = 9
            case .panelR: kind = 10
            case .panelL: kind = 11
            case .workLine: kind = 12
            case .signWorks: kind = 13
            case .signCloseL: kind = 14
            case .signCloseR: kind = 15
            case .signOpenL: kind = 16
            case .signOpenR: kind = 17
            case .signEnd: kind = 18
            }
            return Snapshot3D.Spot(id: ObjectIdentifier(h), x: h.node.position.x, y: h.node.position.y,
                                   w: h.node.size.width, h: h.node.size.height, kind: kind)
        }
        return s
    }

    /// Devuelve y reinicia la sacudida pendiente (0 si no hubo).
    func consumeShake() -> CGFloat {
        let k = shakeKick
        shakeKick = 0
        return k
    }
}
