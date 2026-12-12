import SceneKit
import SpriteKit
import CoreGraphics
import Foundation
import Combine
#if canImport(UIKit)
import UIKit
private typealias PFont = UIFont
#else
import AppKit
private typealias PFont = NSFont
#endif

#if os(macOS)
private typealias SF = CGFloat
#else
private typealias SF = Float
#endif

private func v3(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNVector3 {
    SCNVector3(SF(x), SF(y), SF(z))
}

/// Vista 3D con cámara de persecución, estilo "runner".
/// No tiene lógica de juego: cada fotograma lee la `Snapshot3D` de la escena de
/// SpriteKit (que sigue haciendo toda la simulación) y mueve los modelos 3D.
///
/// Escala: un carril mide 3 unidades. X es lateral, Y es altura y el avance es -Z.
final class Renderer3D: ObservableObject {

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private weak var game: GameScene?

    // Constantes de mundo
    private let laneUnits: CGFloat = 3
    private let tileLength: CGFloat = 12
    private let tileCount = 9
    private let treePeriod: CGFloat = 96

    // Nodos
    private let aimNode = SCNNode()
    private let ambientNode = SCNNode()
    private let sunNode = SCNNode()
    private let tilesRoot = SCNNode()
    private let treesRoot = SCNNode()
    private let entities = SCNNode()
    private let fxRoot = SCNNode()
    private var tiles: [SCNNode] = []
    private var trees: [(node: SCNNode, z0: CGFloat)] = []
    private var playerNode: SCNNode?
    private var playerBlob = SCNNode()
    private var headlight = SCNNode()
    private var rainNode: SCNNode?
    private var exitRoot: SCNNode?
    private var exitBuiltFor = -1
    private var shieldFx = SCNNode()
    private var flameFx = SCNNode()
    private var magnetFx = SCNNode()
    private let speedLines = SCNNode()
    private var speedPS: SCNParticleSystem?
    private var pickupNodes: [ObjectIdentifier: SCNNode] = [:]
    private var camRoll: CGFloat = 0
    private var baseSky = RGB(0.6, 0.78, 0.94)
    private var baseAmbient: CGFloat = 620
    /// Rayos durante la lluvia: cuenta atrás hasta el siguiente y brillo actual.
    private var lightningIn: Double = 6
    private var lightningAmt: CGFloat = 0
    private var baseSun: CGFloat = 850
    private var baseFogStart: CGFloat = 30
    private var baseFogEnd: CGFloat = 72
    private let headSpot = SCNLight()
    private var weatherNow: Weather = .clear
    private var reduceFx: Bool {
        UserDefaults.standard.bool(forKey: "salida.reduceFx") || ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private let skyRoot = SCNNode()
    private var ghostNode: SCNNode?
    private var landKick: CGFloat = 0
    private var duckAmt: CGFloat = 0
    private var headlightZ: CGFloat = -2
    private var tunnelAmt: CGFloat = 0
    private let tunnelRoot = SCNNode()
    private var tunnelLamps: [(node: SCNNode, z0: CGFloat)] = []
    private var roadMaterial: SCNMaterial?
    private var wasAirborne = false

    private var carNodes: [ObjectIdentifier: SCNNode] = [:]
    private var coinNodes: [ObjectIdentifier: SCNNode] = [:]
    private var groundNodes: [ObjectIdentifier: SCNNode] = [:]

    // Estado
    private var configuredKey = ""
    private var camX: CGFloat = 0
    private var shakeAmp: CGFloat = 0
    private var shakeT: CGFloat = 0
    private var textureCache: [String: SCNMaterial] = [:]
    private var imageCache: [String: CGImage] = [:]

    init(game: GameScene) {
        self.game = game
        setupStatic()
        game.onFrame = { [weak self] in self?.sync() }
        game.onFloat = { [weak self] text, point, color in self?.popup(text, at: point, color: color) }
    }

    deinit {
        game?.onFrame = nil
        game?.onFloat = nil
    }

    // MARK: - Escena base

    /// Pausa de verdad: congela también partículas, giros y animaciones del 3D.
    func setPaused(_ paused: Bool) {
        scene.isPaused = paused
    }

    private func setupStatic() {
        let camera = SCNCamera()
        camera.fieldOfView = 62
        camera.zNear = 0.1
        camera.zFar = 160
        cameraNode.camera = camera
        cameraNode.position = v3(0, 6.3, 12)
        aimNode.position = v3(0, 1.4, -12)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 600
        ambientNode.light = ambient

        headSpot.type = .spot
        headSpot.intensity = 3800
        headSpot.color = SKColor(red: 1, green: 0.95, blue: 0.78, alpha: 1)
        headSpot.spotInnerAngle = 25
        headSpot.spotOuterAngle = 85
        headSpot.attenuationStartDistance = 4
        headSpot.attenuationEndDistance = 65

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 850
        sunNode.light = sun
        sunNode.eulerAngles = v3(-1.0, 0.5, 0)

        let root = scene.rootNode
        root.addChildNode(cameraNode)
        root.addChildNode(aimNode)
        root.addChildNode(ambientNode)
        // El faro vive siempre en la escena, fuera del coche: si su nodo se oculta (parpadeo al
        // chocar) cambia el número de luces y Metal aborta con u_lightIndicesBuffer.
        headlight.light = headSpot
        root.addChildNode(headlight)
        root.addChildNode(sunNode)
        root.addChildNode(tilesRoot)
        root.addChildNode(treesRoot)
        root.addChildNode(entities)
        root.addChildNode(fxRoot)
        root.addChildNode(skyRoot)
        scene.fogColor = SKColor(white: 0.8, alpha: 1)

        // Líneas de velocidad: rayitas que vuelan hacia la cámara
        let ps = SCNParticleSystem()
        ps.birthRate = 0
        ps.particleLifeSpan = 0.7
        ps.particleVelocity = 75
        ps.emittingDirection = v3(0, 0, 1)
        ps.emitterShape = SCNBox(width: 28, height: 9, length: 1, chamferRadius: 0)
        ps.particleImage = TextureFactory.dropImage()
        ps.particleSize = 0.05
        ps.stretchFactor = 1.8
        ps.particleColor = SKColor(white: 1, alpha: 0.3)
        ps.blendMode = .additive
        speedLines.position = v3(0, 4, -46)
        speedLines.addParticleSystem(ps)
        root.addChildNode(speedLines)
        speedPS = ps
    }

    // MARK: - Materiales y texturas

    private func mat(_ color: SKColor, shiny: CGFloat = 0.5, emission: SKColor? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = SKColor(white: 1, alpha: 1)
        m.shininess = shiny
        if let emission { m.emission.contents = emission }
        return m
    }

    private func flatMaterial(image: CGImage?) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }

    private func cached(_ key: String, _ make: () -> CGImage?) -> CGImage? {
        if let image = imageCache[key] { return image }
        let image = make()
        if let image { imageCache[key] = image }
        return image
    }

    /// Mosaico de calzada: asfalto, huellas, líneas, arcén y bordillos.
    private func roadTileImage(style: StageStyle, seed: UInt64) -> CGImage? {
        let ppu: CGFloat = 24
        let W: CGFloat = 17
        let H = tileLength
        return TextureFactory.render(size: CGSize(width: W * ppu, height: H * ppu), scale: 1) { ctx in
            ctx.setShouldAntialias(false)
            func px(_ worldX: CGFloat) -> CGFloat { (worldX + 8.5) * ppu }

            // Asfalto y arcén
            ctx.setFillColor(style.asphalt.cg)
            ctx.fill(CGRect(x: px(-7.5), y: 0, width: 12 * ppu, height: H * ppu))
            ctx.setFillColor(style.asphalt.shade(1.45).cg)
            ctx.fill(CGRect(x: px(4.5), y: 0, width: 3 * ppu, height: H * ppu))

            // Bordillos rojiblancos
            for k in 0..<Int(H / 3) {
                let red = k % 2 == 0
                ctx.setFillColor(red ? CGColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1) : CGColor(gray: 0.95, alpha: 1))
                let y = CGFloat(k) * 3 * ppu
                ctx.fill(CGRect(x: 0, y: y, width: ppu, height: 3 * ppu))
                ctx.fill(CGRect(x: px(7.5), y: y, width: ppu, height: 3 * ppu))
            }

            // Huellas de neumático
            for lane in 0..<5 {
                let c = CGFloat(lane - 2) * 3
                for off in [-0.75, 0.75] {
                    ctx.setFillColor(CGColor(gray: 0, alpha: 0.08))
                    ctx.fill(CGRect(x: px(c + CGFloat(off)) - 0.22 * ppu, y: 0, width: 0.44 * ppu, height: H * ppu))
                }
            }

            // Granulado
            var g = SplitMix64(seed: seed)
            let count = Int(W * H * ppu * ppu / 60)
            for _ in 0..<count {
                let x = CGFloat(Double.random(in: 0..<1, using: &g)) * (W - 2) * ppu + ppu
                let y = CGFloat(Double.random(in: 0..<1, using: &g)) * H * ppu
                let light = Double.random(in: 0..<1, using: &g) < 0.45
                let a = 0.05 + Double.random(in: 0..<1, using: &g) * 0.10
                let d = 1 + CGFloat(Int(Double.random(in: 0..<1, using: &g) * 2.2))
                ctx.setFillColor(light ? CGColor(gray: 1, alpha: a) : CGColor(gray: 0, alpha: a * 1.4))
                ctx.fill(CGRect(x: x, y: y, width: d, height: d))
            }

            // Líneas continuas (borde izquierdo, arcén y borde derecho)
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.92))
            let lw = 0.16 * ppu
            for wx in [-7.5, 4.5, 7.5] as [CGFloat] {
                ctx.fill(CGRect(x: px(wx) - lw / 2, y: 0, width: lw, height: H * ppu))
            }
            // Discontinuas
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.8))
            for wx in [-4.5, -1.5, 1.5] as [CGFloat] {
                var y: CGFloat = 0
                while y < H {
                    ctx.fill(CGRect(x: px(wx) - lw / 2, y: y * ppu, width: lw, height: 3 * ppu))
                    y += 6
                }
            }
        }
    }

    private func grassImage(style: StageStyle, seed: UInt64) -> CGImage? {
        TextureFactory.render(size: CGSize(width: 128, height: 128), scale: 1) { ctx in
            ctx.setShouldAntialias(false)
            ctx.setFillColor(style.grass.cg)
            ctx.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            var g = SplitMix64(seed: seed)
            for _ in 0..<900 {
                let x = CGFloat(Double.random(in: 0..<1, using: &g)) * 128
                let y = CGFloat(Double.random(in: 0..<1, using: &g)) * 128
                let light = Double.random(in: 0..<1, using: &g) < 0.5
                let a = 0.06 + Double.random(in: 0..<1, using: &g) * 0.12
                ctx.setFillColor(light ? CGColor(gray: 1, alpha: a) : CGColor(gray: 0, alpha: a))
                ctx.fill(CGRect(x: x, y: y, width: 2, height: 3))
            }
        }
    }

    private func chevronStripImage() -> CGImage? {
        TextureFactory.render(size: CGSize(width: 96, height: 192), scale: 1) { ctx in
            ctx.setFillColor(CGColor(red: 0.0, green: 0.52, blue: 0.34, alpha: 0.55))
            ctx.fill(CGRect(x: 0, y: 0, width: 96, height: 192))
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
            ctx.setLineWidth(9)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: 22, y: 60))
            ctx.addLine(to: CGPoint(x: 48, y: 100))
            ctx.addLine(to: CGPoint(x: 74, y: 60))
            ctx.strokePath()
        }
    }

    // MARK: - Configuración por tramo / clima

    private func configureIfNeeded(_ s: Snapshot3D) {
        let key = "\(s.stage)-\(s.weather)"
        guard key != configuredKey else { return }
        configuredKey = key

        let styleIndex = s.stage % StageStyle.all.count
        let seed = UInt64(1000 + styleIndex)

        // Calzada y hierba
        let roadMat = flatMaterial(image: cached("road-\(styleIndex)") { roadTileImage(style: s.style, seed: seed) })
        roadMat.lightingModel = .lambert
        roadMat.writesToDepthBuffer = true
        roadMaterial = roadMat
        let grassMat = flatMaterial(image: cached("grass-\(styleIndex)") { grassImage(style: s.style, seed: seed &+ 7) })
        grassMat.lightingModel = .lambert
        grassMat.writesToDepthBuffer = true
        grassMat.diffuse.wrapS = .repeat
        grassMat.diffuse.wrapT = .repeat
        grassMat.diffuse.contentsTransform = SCNMatrix4MakeScale(12, 2.4, 1)

        tilesRoot.childNodes.forEach { $0.removeFromParentNode() }
        tiles.removeAll()
        let roadPlane = SCNPlane(width: 17, height: tileLength)
        roadPlane.materials = [roadMat]
        let grassPlane = SCNPlane(width: 60, height: tileLength)
        grassPlane.materials = [grassMat]
        for _ in 0..<tileCount {
            let tile = SCNNode()
            let road = SCNNode(geometry: roadPlane)
            road.eulerAngles = v3(-.pi / 2, 0, 0)
            tile.addChildNode(road)
            for side in [-1.0, 1.0] as [CGFloat] {
                let grass = SCNNode(geometry: grassPlane)
                grass.eulerAngles = v3(-.pi / 2, 0, 0)
                grass.position = v3(side * (8.5 + 30), -0.03, 0)
                tile.addChildNode(grass)
            }
            tilesRoot.addChildNode(tile)
            tiles.append(tile)
        }

        buildTrees(style: s.style, seed: seed)
        buildSky(style: s.style, seed: seed)
        applyWeather(s)
    }

    /// Túnel: paredes, techo y lámparas que pasan. Aparece y desaparece con un fundido.
    private func buildTunnel() {
        let roadW = laneUnits * 5
        let wall = mat(SKColor(white: 0.20, alpha: 1), shiny: 0.2)
        let roof = mat(SKColor(white: 0.12, alpha: 1), shiny: 0.1)
        let len: CGFloat = 136
        for side in [-1.0, 1.0] as [CGFloat] {
            let n = SCNNode(geometry: SCNBox(width: 1.0, height: 11, length: len, chamferRadius: 0))
            n.geometry?.materials = [wall]
            n.position = v3(side * (roadW / 2 + 1.5), 5.5, -len / 2 + 16)
            tunnelRoot.addChildNode(n)
        }
        let top = SCNNode(geometry: SCNBox(width: roadW + 5, height: 1.0, length: len, chamferRadius: 0))
        top.geometry?.materials = [roof]
        top.position = v3(0, 11, -len / 2 + 16)
        tunnelRoot.addChildNode(top)
        let lampMat = SCNMaterial()
        lampMat.lightingModel = .constant
        lampMat.diffuse.contents = SKColor(red: 1, green: 0.92, blue: 0.7, alpha: 1)
        lampMat.emission.contents = SKColor(red: 1, green: 0.92, blue: 0.7, alpha: 1)
        for i in 0..<11 {
            let lamp = SCNNode(geometry: SCNBox(width: 6, height: 0.2, length: 0.8, chamferRadius: 0))
            lamp.geometry?.materials = [lampMat]
            lamp.position = v3(0, 10.4, 0)
            tunnelRoot.addChildNode(lamp)
            tunnelLamps.append((lamp, CGFloat(i) * 12))
        }
    }

    /// Horizonte (colinas o edificios) y nubes que se desplazan despacio.
    private func buildSky(style: StageStyle, seed: UInt64) {
        skyRoot.childNodes.forEach { $0.removeFromParentNode() }
        var g = SplitMix64(seed: seed &+ 5)
        func r() -> CGFloat { CGFloat(Double.random(in: 0..<1, using: &g)) }

        if style.name == "Ciudad" {
            let wall = mat(RGB(0.36, 0.40, 0.48).sk, shiny: 0.2)
            for i in 0..<16 {
                let side: CGFloat = i % 2 == 0 ? -1 : 1
                let bw = 4 + r() * 5
                let bh = 8 + r() * 22
                let bd = 4 + r() * 5
                let b = SCNNode(geometry: SCNBox(width: bw, height: bh, length: bd, chamferRadius: 0))
                b.geometry?.materials = [wall]
                b.position = v3(side * (16 + r() * 34), bh / 2, -22 - r() * 34)
                skyRoot.addChildNode(b)
            }
        } else {
            let hillMat = mat(style.deco.shade(0.7).sk, shiny: 0.1)
            for i in 0..<10 {
                let side: CGFloat = i % 2 == 0 ? -1 : 1
                let hill = SCNNode(geometry: SCNSphere(radius: 1))
                hill.geometry?.materials = [hillMat]
                hill.scale = v3(10 + r() * 10, 4 + r() * 6, 8)
                hill.position = v3(side * (24 + r() * 44), -1, -46 - r() * 8)
                skyRoot.addChildNode(hill)
            }
        }

        let cloudMat = SCNMaterial()
        cloudMat.lightingModel = .constant
        cloudMat.diffuse.contents = SKColor(white: 1, alpha: 1)
        cloudMat.transparency = 0.85
        for _ in 0..<8 {
            let cloud = SCNNode()
            for j in 0..<3 {
                let puff = SCNNode(geometry: SCNSphere(radius: 3 + r() * 2))
                puff.geometry?.materials = [cloudMat]
                puff.position = v3(CGFloat(j) * 3.2 - 3, r() * 1.2, 0)
                puff.scale = v3(1.4, 0.55, 1)
                cloud.addChildNode(puff)
            }
            cloud.position = v3(-70 + r() * 140, 28 + r() * 12, -42 - r() * 24)
            let drift = 50 + Double(r()) * 30
            cloud.runAction(.repeatForever(.sequence([
                .moveBy(x: 24, y: 0, z: 0, duration: drift),
                .moveBy(x: -24, y: 0, z: 0, duration: drift)
            ])))
            skyRoot.addChildNode(cloud)
        }
    }

    private func buildTrees(style: StageStyle, seed: UInt64) {
        treesRoot.childNodes.forEach { $0.removeFromParentNode() }
        trees.removeAll()
        var g = SplitMix64(seed: seed &+ 99)
        let trunkMat = mat(SKColor(red: 0.30, green: 0.20, blue: 0.12, alpha: 1), shiny: 0.1)
        let leafA = mat(style.deco.sk, shiny: 0.2)
        let leafB = mat(style.deco.shade(1.25).sk, shiny: 0.2)
        for i in 0..<44 {
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            let x = side * (CGFloat(Double.random(in: 0..<1, using: &g)) * 22 + 10.5)
            let z0 = CGFloat(Double.random(in: 0..<1, using: &g)) * treePeriod
            let sc = CGFloat(0.8 + Double.random(in: 0..<1, using: &g) * 1.0)

            let tree = SCNNode()
            let trunk = SCNNode(geometry: SCNCylinder(radius: 0.28, height: 2.2))
            trunk.geometry?.materials = [trunkMat]
            trunk.position = v3(0, 1.1, 0)
            tree.addChildNode(trunk)
            let crown = SCNNode(geometry: SCNSphere(radius: 1.7))
            crown.geometry?.materials = [i % 3 == 0 ? leafB : leafA]
            crown.position = v3(0, 3.3, 0)
            crown.scale = v3(1, 1.15, 1)
            tree.addChildNode(crown)
            tree.scale = v3(sc, sc, sc)
            tree.position = v3(x, 0, 0)
            treesRoot.addChildNode(tree)
            trees.append((tree, z0))
        }
    }

    /// Ciclo continuo día → atardecer → noche → amanecer según la distancia recorrida.
    private func applyDayCycle(_ s: Snapshot3D) {
        guard weatherNow != .night else { return }
        let cycles = (s.distance / max(1, s.unit)) / 30000
        let phase = 0.5 + 0.5 * sin(cycles * 2 * .pi + .pi / 2)       // 1 mediodía, 0 medianoche
        let day = max(0.22, min(1, (phase - 0.12) / 0.55))

        func mix(_ a: RGB, _ b: RGB, _ t: CGFloat) -> RGB {
            let k = Double(max(0, min(1, t)))
            return RGB(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k)
        }
        let night = RGB(0.07, 0.09, 0.18)
        let dusk = mix(RGB(0.90, 0.46, 0.28), baseSky, 0.25)
        let sky = day < 0.5 ? mix(night, dusk, day * 2) : mix(dusk, baseSky, (day - 0.5) * 2)

        scene.background.contents = sky.sk
        scene.fogColor = sky.sk
        scene.fogStartDistance = baseFogStart * (0.8 + 0.2 * day)
        scene.fogEndDistance = baseFogEnd * (0.85 + 0.15 * day)
        if weatherNow == .rain {
            lightningIn -= 1.0 / 60
            if lightningIn <= 0 {
                lightningAmt = 1
                lightningIn = Double.random(in: 7...16)
            }
        }
        lightningAmt = max(0, lightningAmt - 0.06)
        let bolt = lightningAmt * (Int(lightningAmt * 10) % 2 == 0 ? 1 : 0.35)
        ambientNode.light?.intensity = baseAmbient * (0.5 + 0.5 * day) * (1 - 0.55 * tunnelAmt) + 1600 * bolt
        sunNode.light?.intensity = baseSun * day * (1 - 0.85 * tunnelAmt)
        headSpot.intensity = (day < 0.45 || weatherNow == .night) ? 3800 : 0
        skyRoot.opacity = day * (1 - tunnelAmt)
    }

    private func applyWeather(_ s: Snapshot3D) {
        rainNode?.removeFromParentNode()
        rainNode = nil
        headSpot.intensity = 0

        let sky: RGB
        var fogStart: CGFloat = 30
        var fogEnd: CGFloat = 72
        var ambient: CGFloat = 620
        var sun: CGFloat = 850
        switch s.weather {
        case .clear:
            sky = RGB(0.60, 0.78, 0.94)
        case .rain:
            sky = RGB(0.42, 0.47, 0.54)
            fogStart = 26; fogEnd = 85; ambient = 480; sun = 420
            let rain = SCNParticleSystem()
            rain.birthRate = 380
            rain.particleLifeSpan = 0.7
            rain.particleVelocity = 46
            rain.emittingDirection = v3(0, -1, 0)
            rain.spreadingAngle = 4
            rain.emitterShape = SCNBox(width: 46, height: 0.1, length: 70, chamferRadius: 0)
            rain.particleImage = TextureFactory.dropImage()
            rain.particleSize = 0.035
            rain.stretchFactor = 0.4
            rain.particleColor = SKColor(white: 1, alpha: 0.22)
            rain.blendMode = .alpha
            let node = SCNNode()
            node.position = v3(0, 24, -18)
            node.addParticleSystem(rain)
            fxRoot.addChildNode(node)
            rainNode = node
        case .night:
            sky = RGB(0.07, 0.09, 0.18)
            fogStart = 26; fogEnd = 95; ambient = 420; sun = 160
            headSpot.intensity = 3800
        case .fog:
            sky = RGB(0.78, 0.80, 0.83)
            fogStart = 16; fogEnd = 68
        }
        if let road = roadMaterial {
            if s.weather == .rain {
                road.lightingModel = .blinn
                road.specular.contents = SKColor(white: 0.55, alpha: 1)
                road.shininess = 0.7
            } else {
                road.lightingModel = .lambert
            }
        }
        baseSky = sky
        baseAmbient = ambient
        baseSun = sun
        baseFogStart = fogStart
        baseFogEnd = fogEnd
        weatherNow = s.weather
        skyRoot.opacity = s.weather == .night ? 0 : 1
        scene.background.contents = sky.sk
        scene.fogColor = sky.sk
        scene.fogStartDistance = fogStart
        scene.fogEndDistance = fogEnd
        ambientNode.light?.intensity = ambient
        sunNode.light?.intensity = sun
    }

    // MARK: - Modelos

    private func buildVehicle(kind: VehicleKind, w: CGFloat, l: CGFloat, body: RGB, accent: RGB,
                              emergency: Bool = false) -> SCNNode {
        let root = SCNNode()
        let bodyMat = mat(body.sk, shiny: 0.9)
        let bodyDark = mat(body.shade(0.8).sk, shiny: 0.6)
        let glass = mat(SKColor(red: 0.05, green: 0.09, blue: 0.14, alpha: 1), shiny: 1.0)
        let accentMat = mat(accent.sk, shiny: 0.5)
        let wheelMat = mat(SKColor(white: 0.04, alpha: 1), shiny: 0.1)
        let hubMat = mat(SKColor(white: 0.55, alpha: 1), shiny: 0.8)

        func box(_ bw: CGFloat, _ bh: CGFloat, _ bl: CGFloat, _ round: CGFloat, _ m: SCNMaterial,
                 y: CGFloat, z: CGFloat = 0, x: CGFloat = 0) {
            let g = SCNBox(width: bw, height: bh, length: bl, chamferRadius: round)
            g.materials = [m]
            let n = SCNNode(geometry: g)
            n.position = v3(x, y, z)
            root.addChildNode(n)
        }

        let wheelZs: [CGFloat]
        switch kind {
        case .car:
            box(w, 0.62, l, 0.22, bodyMat, y: 0.68)
            box(w * 0.14, 0.03, l * 0.92, 0, accentMat, y: 1.0)
            box(w * 0.84, 0.56, l * 0.44, 0.2, glass, y: 1.2, z: l * 0.06)
            box(w * 0.78, 0.07, l * 0.30, 0.03, bodyDark, y: 1.5, z: l * 0.06)
            wheelZs = [-l * 0.30, l * 0.30]
        case .van:
            box(w, 0.7, l, 0.2, bodyMat, y: 0.74)
            box(w * 0.94, 1.1, l * 0.66, 0.15, mat(body.shade(1.12).sk, shiny: 0.6), y: 1.5, z: l * 0.16)
            box(w * 0.84, 0.5, l * 0.24, 0.12, glass, y: 1.35, z: -l * 0.30)
            box(w * 0.96, 0.12, l * 0.66, 0, accentMat, y: 1.35, z: l * 0.16)
            wheelZs = [-l * 0.30, l * 0.28]
        case .truck:
            box(w * 0.96, 0.7, l, 0.15, bodyDark, y: 0.78)
            box(w * 0.92, 1.4, l * 0.2, 0.18, bodyMat, y: 1.5, z: -l * 0.38)
            box(w * 0.80, 0.5, l * 0.12, 0.1, glass, y: 1.85, z: -l * 0.45)
            box(w * 0.98, 2.2, l * 0.72, 0.1, mat(SKColor(white: 0.9, alpha: 1), shiny: 0.4), y: 1.9, z: l * 0.14)
            box(w, 0.28, l * 0.72, 0, accentMat, y: 1.55, z: l * 0.14)
            wheelZs = [-l * 0.38, l * 0.18, l * 0.34]
        case .boss:
            let cargo = mat(SKColor(red: 0.20, green: 0.22, blue: 0.28, alpha: 1), shiny: 0.4)
            box(w * 0.98, 0.8, l, 0.15, bodyDark, y: 0.85)
            box(w * 0.94, 1.8, l * 0.10, 0.2, bodyMat, y: 1.7, z: -l * 0.45)
            box(w * 0.82, 0.6, l * 0.05, 0.1, glass, y: 2.2, z: -l * 0.495)
            box(w * 1.0, 3.0, l * 0.84, 0.12, cargo, y: 2.4, z: l * 0.06)
            box(w * 1.02, 0.35, l * 0.84, 0, accentMat, y: 1.8, z: l * 0.06)
            let warning = mat(SKColor(red: 1, green: 0.78, blue: 0.1, alpha: 1), shiny: 0.3)
            box(w * 0.9, 0.5, 0.06, 0, warning, y: 1.1, z: l / 2 + 0.04)
            wheelZs = [-l * 0.43, -l * 0.06, l * 0.12, l * 0.30, l * 0.42]
        case .bike:
            let suit = mat(SKColor(white: 0.14, alpha: 1), shiny: 0.4)
            box(w * 0.5, 0.5, l * 0.80, 0.18, bodyMat, y: 0.75)
            box(w * 0.5, 0.34, l * 0.20, 0.12, accentMat, y: 1.05, z: -l * 0.08)
            box(w * 0.95, 0.75, l * 0.24, 0.2, suit, y: 1.5, z: l * 0.12)
            let helmet = SCNNode(geometry: SCNSphere(radius: 0.3))
            helmet.geometry?.materials = [mat(body.shade(1.3).sk, shiny: 0.9)]
            helmet.position = v3(0, 2.15, l * 0.06)
            root.addChildNode(helmet)
            box(w * 1.15, 0.08, 0.1, 0.03, wheelMat, y: 1.3, z: -l * 0.30)
            for z in [-l * 0.34, l * 0.34] as [CGFloat] {
                let cyl = SCNCylinder(radius: 0.42, height: 0.2)
                cyl.materials = [wheelMat]
                let wheel = SCNNode(geometry: cyl)
                wheel.eulerAngles = v3(0, 0, .pi / 2)
                wheel.position = v3(0, 0.42, z)
                root.addChildNode(wheel)
            }
            // Intermitentes: lámparas naranjas pequeñas, delante y detrás, en el lado al que va a girar
            let amber = SKColor(red: 1, green: 0.62, blue: 0.05, alpha: 1)
            for side in [-1.0, 1.0] as [CGFloat] {
                let group = SCNNode()
                group.name = "sig\(Int(side))"
                group.isHidden = true
                for (x, y, z) in [(w * 0.58, 1.3, -l * 0.30), (w * 0.30, 1.0, l * 0.42)] as [(CGFloat, CGFloat, CGFloat)] {
                    let lamp = SCNNode(geometry: SCNBox(width: 0.2, height: 0.16, length: 0.12, chamferRadius: 0.04))
                    lamp.geometry?.materials = [mat(amber, shiny: 0.8, emission: amber)]
                    lamp.position = v3(side * x, y, z)
                    group.addChildNode(lamp)
                    let halo = glowSprite(amber, size: 1.1)
                    halo.position = v3(side * x, y, z)
                    group.addChildNode(halo)
                }
                root.addChildNode(group)
            }
            wheelZs = []
        }

        for z in wheelZs {
            for side in [-1.0, 1.0] as [CGFloat] {
                let cyl = SCNCylinder(radius: 0.38, height: 0.34)
                cyl.materials = [wheelMat]
                let wheel = SCNNode(geometry: cyl)
                wheel.eulerAngles = v3(0, 0, .pi / 2)
                wheel.position = v3(side * (w / 2 - 0.05), 0.38, z)
                root.addChildNode(wheel)
                let hubGeo = SCNCylinder(radius: 0.18, height: 0.36)
                hubGeo.materials = [hubMat]
                let hub = SCNNode(geometry: hubGeo)
                hub.eulerAngles = v3(0, 0, .pi / 2)
                hub.position = wheel.position
                root.addChildNode(hub)
            }
        }

        // Faros y pilotos
        let head = mat(SKColor(white: 1, alpha: 1), shiny: 1, emission: SKColor(red: 1, green: 0.95, blue: 0.7, alpha: 1))
        let tail = mat(SKColor(red: 0.5, green: 0, blue: 0, alpha: 1), shiny: 0.5, emission: SKColor(red: 1, green: 0.1, blue: 0.1, alpha: 1))
        for side in [-1.0, 1.0] as [CGFloat] {
            box(w * 0.22, 0.16, 0.06, 0.02, head, y: 0.78, z: -l / 2 - 0.01, x: side * w * 0.3)
            box(w * 0.22, 0.16, 0.06, 0.02, tail, y: 0.78, z: l / 2 + 0.01, x: side * w * 0.3)
        }

        // Luces de emergencia (ambulancia)
        if emergency {
            // Barra de luces pegada al techo: dos celdas rojas y dos azules que destellan por turnos (doble destello).
            // Posición de la barra según el vehículo: techo del coche, de la furgoneta o de la cabina.
            let roofY: CGFloat = kind == .car ? 1.58 : (kind == .truck ? 2.22 : 2.06)
            let barZ: CGFloat = kind == .car ? l * 0.06 : (kind == .truck ? -l * 0.38 : -l * 0.12)
            let base = SCNNode(geometry: SCNBox(width: w * 0.74, height: 0.1, length: 0.36, chamferRadius: 0.03))
            base.geometry?.materials = [mat(SKColor(white: 0.08, alpha: 1), shiny: 0.5)]
            base.position = v3(0, roofY + 0.05, barZ)
            root.addChildNode(base)
            let colors = [SKColor(red: 1, green: 0.08, blue: 0.08, alpha: 1), SKColor(red: 0.1, green: 0.35, blue: 1, alpha: 1)]
            for (i, col) in colors.enumerated() {
                let sign: CGFloat = i == 0 ? -1 : 1
                let dim = SKColor(red: i == 0 ? 0.25 : 0.03, green: 0.03, blue: i == 0 ? 0.03 : 0.3, alpha: 1)
                let lit = SCNNode()
                for cell in 0..<2 {
                    let x = sign * w * (0.09 + 0.19 * CGFloat(cell))
                    let off = SCNNode(geometry: SCNBox(width: w * 0.17, height: 0.12, length: 0.3, chamferRadius: 0.03))
                    off.geometry?.materials = [mat(dim, shiny: 0.8)]
                    off.position = v3(x, roofY + 0.14, barZ)
                    root.addChildNode(off)
                    let on = SCNNode(geometry: SCNBox(width: w * 0.17, height: 0.12, length: 0.3, chamferRadius: 0.03))
                    on.geometry?.materials = [mat(col, shiny: 0.8, emission: col)]
                    on.position = off.position
                    lit.addChildNode(on)
                }
                let halo = glowSprite(col, size: 3.2)
                halo.position = v3(sign * w * 0.19, roofY + 0.3, barZ)
                lit.addChildNode(halo)
                lit.isHidden = i != 0
                let pulse = SCNAction.sequence([.unhide(), .wait(duration: 0.07), .hide(), .wait(duration: 0.07),
                                                .unhide(), .wait(duration: 0.07), .hide(), .wait(duration: 0.35)])
                let delayed = SCNAction.sequence([SCNAction.wait(duration: 0.315), pulse])
                let loop: SCNAction = i == 0 ? pulse : delayed
                lit.runAction(SCNAction.repeatForever(loop))
                root.addChildNode(lit)
            }
        }

        // Sombra
        let blob = SCNPlane(width: w * 1.5, height: l * 1.25)
        let bm = SCNMaterial()
        bm.lightingModel = .constant
        bm.diffuse.contents = SKColor.black
        bm.transparent.contents = cached("blob") { TextureFactory.glowImage() }
        bm.writesToDepthBuffer = false
        blob.materials = [bm]
        let blobNode = SCNNode(geometry: blob)
        blobNode.eulerAngles = v3(-.pi / 2, 0, 0)
        blobNode.position = v3(0, 0.04, 0)
        blobNode.opacity = 0.8
        blobNode.name = "blob"
        root.addChildNode(blobNode)
        return root
    }

    /// Resplandor suave que siempre mira a la cámara (luces de emergencia, intermitentes).
    private func glowSprite(_ color: SKColor, size: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.transparent.contents = cached("blob") { TextureFactory.glowImage() }
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let node = SCNNode(geometry: plane)
        let bb = SCNBillboardConstraint()
        bb.freeAxes = .all
        node.constraints = [bb]
        return node
    }

    private func buildCoin() -> SCNNode {
        let cyl = SCNCylinder(radius: 0.6, height: 0.14)
        let rim = mat(SKColor(red: 0.95, green: 0.70, blue: 0.12, alpha: 1), shiny: 0.9,
                      emission: SKColor(red: 0.25, green: 0.16, blue: 0.0, alpha: 1))
        let face = SCNMaterial()
        face.lightingModel = .constant
        face.diffuse.contents = cached("coin") { TextureFactory.coinImage() }
        cyl.materials = [rim, face, face]
        let disc = SCNNode(geometry: cyl)
        disc.eulerAngles = v3(.pi / 2, 0, 0)
        let holder = SCNNode()
        holder.addChildNode(disc)
        holder.position.y = SF(1.2)
        holder.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.1)))
        let root = SCNNode()
        root.addChildNode(holder)
        return root
    }

    private func buildGround(kind: Int, w: CGFloat, l: CGFloat) -> SCNNode {
        let root = SCNNode()
        switch kind {
        case 2:
            // Rampa: caja inclinada, el borde alto mira hacia delante (-Z)
            let angle: CGFloat = 0.30
            let thick: CGFloat = 0.25
            let box = SCNBox(width: w, height: thick, length: l, chamferRadius: 0.04)
            let side = mat(SKColor(red: 1.0, green: 0.78, blue: 0.10, alpha: 1), shiny: 0.6)
            let dark = mat(SKColor(white: 0.25, alpha: 1), shiny: 0.3)
            let top = SCNMaterial()
            top.lightingModel = .constant
            top.diffuse.contents = cached("ramp") { TextureFactory.rampImage() }
            // Orden de SCNBox: frente, derecha, atrás, izquierda, arriba, abajo
            box.materials = [dark, side, dark, side, top, dark]
            let node = SCNNode(geometry: box)
            node.eulerAngles = v3(angle, 0, 0)
            node.position = v3(0, sin(angle) * l / 2 + thick / 2, 0)
            root.addChildNode(node)
            // Cuña de relleno bajo la rampa
            let fill = SCNBox(width: w * 0.94, height: sin(angle) * l * 0.5, length: l * 0.9, chamferRadius: 0)
            fill.materials = [dark]
            let fillNode = SCNNode(geometry: fill)
            fillNode.position = v3(0, sin(angle) * l * 0.25 - 0.02, l * 0.04)
            fillNode.eulerAngles = v3(angle * 0.9, 0, 0)
            root.addChildNode(fillNode)
        case 3:
            // Obras: tres conos naranjas con banda blanca
            let orange = mat(SKColor(red: 1.0, green: 0.45, blue: 0.08, alpha: 1), shiny: 0.5)
            let white = mat(SKColor(white: 0.95, alpha: 1), shiny: 0.4)
            let base = mat(SKColor(white: 0.1, alpha: 1), shiny: 0.2)
            for x in [-1.0, 0.0, 1.0] as [CGFloat] {
                let b = SCNNode(geometry: SCNBox(width: 0.75, height: 0.08, length: 0.75, chamferRadius: 0.03))
                b.geometry?.materials = [base]
                b.position = v3(x * w * 0.3, 0.04, 0)
                root.addChildNode(b)
                let cone = SCNNode(geometry: SCNCone(topRadius: 0.06, bottomRadius: 0.3, height: 1.0))
                cone.geometry?.materials = [orange]
                cone.position = v3(x * w * 0.3, 0.58, 0)
                root.addChildNode(cone)
                let band = SCNNode(geometry: SCNCone(topRadius: 0.13, bottomRadius: 0.18, height: 0.2))
                band.geometry?.materials = [white]
                band.position = v3(x * w * 0.3, 0.68, 0)
                root.addChildNode(band)
            }
        case 5:
            // Peaje: dos casetas laterales y un dintel azul
            let booth = mat(SKColor(white: 0.78, alpha: 1), shiny: 0.4)
            let blue = mat(SKColor(red: 0.12, green: 0.45, blue: 0.85, alpha: 1), shiny: 0.5)
            let gold = mat(SKColor(red: 1, green: 0.85, blue: 0.2, alpha: 1), shiny: 0.6,
                           emission: SKColor(red: 0.4, green: 0.3, blue: 0, alpha: 1))
            for side in [-1.0, 1.0] as [CGFloat] {
                let b = SCNNode(geometry: SCNBox(width: 0.55, height: 1.6, length: l * 0.7, chamferRadius: 0.06))
                b.geometry?.materials = [booth]
                b.position = v3(side * (w / 2 - 0.3), 0.8, 0)
                root.addChildNode(b)
                let post = SCNNode(geometry: SCNBox(width: 0.22, height: 3.2, length: 0.22, chamferRadius: 0.03))
                post.geometry?.materials = [booth]
                post.position = v3(side * (w / 2 - 0.3), 1.6, 0)
                root.addChildNode(post)
            }
            let lintel = SCNNode(geometry: SCNBox(width: w, height: 0.55, length: 0.35, chamferRadius: 0.05))
            lintel.geometry?.materials = [blue]
            lintel.position = v3(0, 3.3, 0)
            root.addChildNode(lintel)
            let strip = SCNNode(geometry: SCNBox(width: w * 0.8, height: 0.12, length: 0.38, chamferRadius: 0))
            strip.geometry?.materials = [gold]
            strip.position = v3(0, 3.3, 0)
            root.addChildNode(strip)
        case 6:
            // Pórtico bajo: la viga deja unos 1,2 de altura libre
            let yellow = mat(SKColor(red: 1, green: 0.80, blue: 0.10, alpha: 1), shiny: 0.4)
            let black = mat(SKColor(white: 0.07, alpha: 1), shiny: 0.3)
            let steel = mat(SKColor(white: 0.45, alpha: 1), shiny: 0.5)
            for side in [-1.0, 1.0] as [CGFloat] {
                let post = SCNNode(geometry: SCNBox(width: 0.6, height: 2.6, length: 0.6, chamferRadius: 0.05))
                post.geometry?.materials = [steel]
                post.position = v3(side * (w / 2 - 0.3), 1.3, 0)
                root.addChildNode(post)
            }
            let segments = 14
            let segW = (w - 0.4) / CGFloat(segments)
            for i in 0..<segments {
                let seg = SCNNode(geometry: SCNBox(width: segW, height: 0.7, length: 0.8, chamferRadius: 0))
                seg.geometry?.materials = [i % 2 == 0 ? yellow : black]
                seg.position = v3(-(w - 0.4) / 2 + segW * (CGFloat(i) + 0.5), 1.55, 0)
                root.addChildNode(seg)
            }
        default:
            let plane = SCNPlane(width: w, height: l)
            let key: String
            switch kind {
            case 0: key = "pothole"
            case 1: key = "crack"
            case 7: key = "puddle"
            case 8: key = "arrowL"
            case 9: key = "arrowR"
            default: key = "oil"
            }
            plane.materials = [flatMaterial(image: cached(key) {
                switch kind {
                case 0: return TextureFactory.potholeImage()
                case 1: return TextureFactory.crackImage()
                case 7: return TextureFactory.puddleImage()
                case 8: return TextureFactory.arrowImage(left: true)
                case 9: return TextureFactory.arrowImage(left: false)
                default: return TextureFactory.oilImage()
                }
            })]
            let node = SCNNode(geometry: plane)
            node.eulerAngles = v3(-.pi / 2, 0, 0)
            node.position = v3(0, 0.05, 0)
            root.addChildNode(node)
        }
        return root
    }

    private func textNode(_ text: String, color: SKColor, size: CGFloat) -> SCNNode {
        let t = SCNText(string: text, extrusionDepth: 0.08)
        t.font = PFont.boldSystemFont(ofSize: 1)
        t.flatness = 0.05
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        t.materials = [m]
        let node = SCNNode(geometry: t)
        let (mn, mx) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, 0)
        node.scale = v3(size, size, size)
        return node
    }

    private func buildPlayer(_ game: GameScene) {
        playerNode?.removeFromParentNode()
        let car = game.car
        let w = laneUnits * 0.6
        let l = w * car.kind.length
        let node = buildVehicle(kind: car.kind, w: w, l: l, body: car.body, accent: car.accent)
        node.childNode(withName: "blob", recursively: false)?.removeFromParentNode()
        headlightZ = -l / 2
        buildPlayerFx(node, w: w, l: l)
        if !game.plate.isEmpty { node.addChildNode(plateNode(game.plate, w: w, l: l)) }

        ghostNode?.removeFromParentNode()
        ghostNode = nil
        if !game.ghostTrack.isEmpty {
            let ghost = buildVehicle(kind: car.kind, w: w, l: l, body: car.body, accent: car.accent)
            ghost.childNode(withName: "blob", recursively: false)?.removeFromParentNode()
            ghost.opacity = 0.32
            ghost.isHidden = true
            entities.addChildNode(ghost)
            ghostNode = ghost
        }
        entities.addChildNode(node)
        playerNode = node

        playerBlob.removeFromParentNode()
        let blob = SCNPlane(width: w * 1.5, height: l * 1.25)
        let bm = SCNMaterial()
        bm.lightingModel = .constant
        bm.diffuse.contents = SKColor.black
        bm.transparent.contents = cached("blob") { TextureFactory.glowImage() }
        bm.writesToDepthBuffer = false
        blob.materials = [bm]
        playerBlob = SCNNode(geometry: blob)
        playerBlob.eulerAngles = v3(-.pi / 2, 0, 0)
        playerBlob.opacity = 0.8
        entities.addChildNode(playerBlob)
        configuredKey = ""   // vuelve a montar luces con la nueva cabeza
    }

    /// Matrícula trasera con el texto elegido en el garaje.
    private func plateNode(_ text: String, w: CGFloat, l: CGFloat) -> SCNNode {
        let holder = SCNNode()
        let bw = w * 0.52
        let board = SCNNode(geometry: SCNBox(width: bw, height: 0.3, length: 0.04, chamferRadius: 0.02))
        board.geometry?.materials = [mat(SKColor(white: 0.97, alpha: 1), shiny: 0.2)]
        holder.addChildNode(board)
        let t = SCNText(string: text, extrusionDepth: 0.01)
        t.font = PFont.boldSystemFont(ofSize: 1)
        t.flatness = 0.05
        t.materials = [mat(SKColor(white: 0.05, alpha: 1), shiny: 0)]
        let tn = SCNNode(geometry: t)
        let (mn, mx) = tn.boundingBox
        let tw = CGFloat(mx.x - mn.x)
        let th = CGFloat(mx.y - mn.y)
        guard tw > 0, th > 0 else { return holder }
        let sc = min((bw * 0.9) / tw, 0.22 / th)
        tn.scale = v3(sc, sc, sc)
        tn.position = v3(-(CGFloat(mn.x) + tw / 2) * sc, -(CGFloat(mn.y) + th / 2) * sc, 0.03)
        holder.addChildNode(tn)
        holder.position = v3(0, 0.58, l / 2 + 0.03)
        return holder
    }

    private func buildPlayerFx(_ node: SCNNode, w: CGFloat, l: CGFloat) {
        func glass(_ c: SKColor, _ t: CGFloat) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = c
            m.transparency = t
            m.blendMode = .add
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            return m
        }

        shieldFx = SCNNode(geometry: SCNSphere(radius: l * 0.62))
        shieldFx.geometry?.materials = [glass(SKColor(red: 0.25, green: 0.65, blue: 1, alpha: 1), 0.30)]
        shieldFx.position = v3(0, 0.9, 0)
        shieldFx.scale = v3(1, 0.8, 1)
        shieldFx.isHidden = true
        node.addChildNode(shieldFx)

        flameFx = SCNNode()
        for side in [-1.0, 1.0] as [CGFloat] {
            let cone = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.32, height: 2.4))
            cone.geometry?.materials = [glass(SKColor(red: 1, green: 0.55, blue: 0.08, alpha: 1), 0.9)]
            cone.eulerAngles = v3(.pi / 2, 0, 0)
            cone.position = v3(side * w * 0.3, 0.75, l / 2 + 1.2)
            flameFx.addChildNode(cone)
        }
        flameFx.isHidden = true
        node.addChildNode(flameFx)

        magnetFx = SCNNode(geometry: SCNTorus(ringRadius: 2.5, pipeRadius: 0.08))
        magnetFx.geometry?.materials = [glass(SKColor(red: 0.95, green: 0.25, blue: 0.35, alpha: 1), 0.85)]
        magnetFx.position = v3(0, 0.6, 0)
        magnetFx.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.6)))
        magnetFx.isHidden = true
        node.addChildNode(magnetFx)
    }

    private func buildPickup(kind: Int) -> SCNNode {
        let pk = PowerKind(rawValue: kind) ?? .magnet
        let root = SCNNode()

        let plane = SCNPlane(width: 2.2, height: 2.2)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = cached("power-\(kind)") { TextureFactory.powerImage(pk) }
        m.isDoubleSided = true
        plane.materials = [m]
        let icon = SCNNode(geometry: plane)
        icon.position = v3(0, 1.7, 0)
        icon.constraints = [SCNBillboardConstraint()]
        icon.runAction(.repeatForever(.sequence([
            .moveBy(x: 0, y: 0.35, z: 0, duration: 0.6),
            .moveBy(x: 0, y: -0.35, z: 0, duration: 0.6)
        ])))
        root.addChildNode(icon)

        let ring = SCNNode(geometry: SCNTorus(ringRadius: 1.0, pipeRadius: 0.06))
        let rm = SCNMaterial()
        rm.lightingModel = .constant
        rm.diffuse.contents = pk.color.shade(1.3).sk
        ring.geometry?.materials = [rm]
        ring.position = v3(0, 0.15, 0)
        ring.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.4)))
        root.addChildNode(ring)
        return root
    }

    // MARK: - Fotograma

    private func sync() {
        guard let game else { return }
        let s = game.snapshot3D()
        guard s.laneW > 0 else { return }
        let k = laneUnits / s.laneW
        let cx = s.roadLeft + s.laneW * 2.5

        if playerNode == nil { buildPlayer(game) }
        if tunnelRoot.parent == nil {
            buildTunnel()
            tunnelRoot.isHidden = true
            scene.rootNode.addChildNode(tunnelRoot)
        }
        tunnelAmt += ((s.tunnel ? 1 : 0) - tunnelAmt) * 0.06
        configureIfNeeded(s)
        applyDayCycle(s)

        func wx(_ x: CGFloat) -> CGFloat { (x - cx) * k }
        func wz(_ y: CGFloat) -> CGFloat { -(y - s.playerY) * k }

        // Suelo
        let dist = s.distance * k
        tunnelRoot.isHidden = tunnelAmt < 0.03
        tunnelRoot.opacity = tunnelAmt
        if !tunnelRoot.isHidden {
            for lamp in tunnelLamps {
                let sPos = (lamp.z0 + dist).truncatingRemainder(dividingBy: 132)
                lamp.node.position.z = SF(sPos - 120)
            }
        }
        let off = dist.truncatingRemainder(dividingBy: tileLength)
        for (i, tile) in tiles.enumerated() {
            tile.position = v3(0, 0, 12 - tileLength * CGFloat(i) + off)
        }
        for t in trees {
            let sPos = (t.z0 + dist).truncatingRemainder(dividingBy: treePeriod)
            t.node.position.z = SF(sPos - (treePeriod - 12))
        }

        if let ghost = ghostNode {
            if let gx = s.ghostX {
                ghost.isHidden = false
                ghost.position = v3(wx(gx), 0, 0)
            } else {
                ghost.isHidden = true
            }
        }
        syncPlayer(s, wx: wx(s.playerX), jumpHeight: (s.big ? 4.4 : 4.0) * s.jump)
        syncCars(s, k: k, wx: wx, wz: wz)
        syncCoins(s, wx: wx, wz: wz)
        syncGround(s, k: k, wx: wx, wz: wz)
        syncPickups(s, wx: wx, wz: wz)
        syncExit(s, k: k, wz: wz)
        syncLandmark(s, wz: wz)
        syncCamera(s, playerWX: wx(s.playerX), jump: (s.big ? 4.4 : 4.0) * s.jump, game: game)
    }

    private func syncPlayer(_ s: Snapshot3D, wx: CGFloat, jumpHeight: CGFloat) {
        guard let node = playerNode else { return }
        node.position = v3(wx, jumpHeight, 0)
        node.eulerAngles = v3(s.big ? 0.22 * s.jump : 0, s.yaw, 0)
        node.isHidden = s.hidden
        headlight.position = v3(wx, jumpHeight + 1.6, headlightZ)
        duckAmt += (s.duck - duckAmt) * 0.35
        node.scale = v3(1, 1 - 0.45 * duckAmt, 1)
        shieldFx.isHidden = !s.shield
        flameFx.isHidden = !s.turbo
        magnetFx.isHidden = !s.magnet
        if s.turbo {
            let f = CGFloat.random(in: 0.75...1.25)
            flameFx.scale = v3(1, 1, f)
        }
        playerBlob.position = v3(wx, 0.05, 0)
        let shrink = 1 - 0.35 * min(1, jumpHeight / 3)
        playerBlob.scale = v3(shrink, shrink, 1)
        playerBlob.opacity = 0.8 * shrink
    }

    private func syncCars(_ s: Snapshot3D, k: CGFloat, wx: (CGFloat) -> CGFloat, wz: (CGFloat) -> CGFloat) {
        var seen = Set<ObjectIdentifier>()
        for c in s.cars {
            seen.insert(c.id)
            let node: SCNNode
            if let existing = carNodes[c.id] {
                node = existing
            } else {
                node = buildVehicle(kind: c.kind, w: c.w * k, l: c.l * k, body: c.body, accent: c.accent,
                                    emergency: c.emergency)
                entities.addChildNode(node)
                carNodes[c.id] = node
            }
            node.position = v3(wx(c.x), 0, wz(c.y))
            if c.kind == .bike {
                let blinkOn = Int(Date().timeIntervalSinceReferenceDate * 3.4) % 2 == 0
                for dir in [-1, 1] {
                    node.childNode(withName: "sig\(dir)", recursively: false)?.isHidden = !(c.signal == dir && blinkOn)
                }
            }
            node.opacity = c.alpha
            node.eulerAngles = v3(0, c.rot, 0)
        }
        for (id, node) in carNodes where !seen.contains(id) {
            node.removeFromParentNode()
            carNodes[id] = nil
        }
    }

    private func syncCoins(_ s: Snapshot3D, wx: (CGFloat) -> CGFloat, wz: (CGFloat) -> CGFloat) {
        var seen = Set<ObjectIdentifier>()
        for c in s.coins {
            seen.insert(c.id)
            let node: SCNNode
            if let existing = coinNodes[c.id] {
                node = existing
            } else {
                node = buildCoin()
                entities.addChildNode(node)
                coinNodes[c.id] = node
            }
            node.position = v3(wx(c.x), 0, wz(c.y))
        }
        for (id, node) in coinNodes where !seen.contains(id) {
            coinNodes[id] = nil
            // Si estaba cerca del jugador, se recogió: efecto de destello
            if abs(node.position.z) < 4 {
                node.runAction(.sequence([
                    .group([.scale(to: 1.9, duration: 0.18), .fadeOut(duration: 0.18)]),
                    .removeFromParentNode()
                ]))
            } else {
                node.removeFromParentNode()
            }
        }
    }

    private func syncPickups(_ s: Snapshot3D, wx: (CGFloat) -> CGFloat, wz: (CGFloat) -> CGFloat) {
        var seen = Set<ObjectIdentifier>()
        for p in s.pickups {
            seen.insert(p.id)
            let node: SCNNode
            if let existing = pickupNodes[p.id] {
                node = existing
            } else {
                node = buildPickup(kind: p.kind)
                entities.addChildNode(node)
                pickupNodes[p.id] = node
            }
            node.position = v3(wx(p.x), 0, wz(p.y))
        }
        for (id, node) in pickupNodes where !seen.contains(id) {
            pickupNodes[id] = nil
            if abs(node.position.z) < 4 {
                node.runAction(.sequence([
                    .group([.scale(to: 2.2, duration: 0.25), .fadeOut(duration: 0.25)]),
                    .removeFromParentNode()
                ]))
            } else {
                node.removeFromParentNode()
            }
        }
    }

    private func syncGround(_ s: Snapshot3D, k: CGFloat, wx: (CGFloat) -> CGFloat, wz: (CGFloat) -> CGFloat) {
        var seen = Set<ObjectIdentifier>()
        for h in s.ground {
            seen.insert(h.id)
            let node: SCNNode
            if let existing = groundNodes[h.id] {
                node = existing
            } else {
                node = buildGround(kind: h.kind, w: h.w * k, l: h.h * k)
                entities.addChildNode(node)
                groundNodes[h.id] = node
            }
            node.position = v3(wx(h.x), 0, wz(h.y))
        }
        for (id, node) in groundNodes where !seen.contains(id) {
            node.removeFromParentNode()
            groundNodes[id] = nil
        }
    }

    // MARK: - Edificios de urgencias

    private var landmarkNode: SCNNode?
    private var landmarkKey = -1

    /// Edificio junto a la carretera hacia el que va el vehículo prioritario:
    /// una casa en llamas, un hospital o una comisaría.
    private func syncLandmark(_ s: Snapshot3D, wz: (CGFloat) -> CGFloat) {
        guard s.landmark != 0 else {
            landmarkNode?.removeFromParentNode()
            landmarkNode = nil
            landmarkKey = -1
            return
        }
        let side: CGFloat = s.landmarkSide < 0 ? -1 : 1
        let key = s.landmark * 10 + (s.landmarkSide < 0 ? 1 : 0)
        if landmarkNode == nil || landmarkKey != key {
            landmarkNode?.removeFromParentNode()
            let root = SCNNode()
            let face: CGFloat = -side * .pi / 2
            func block(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ m: SCNMaterial, x: CGFloat = 0, y: CGFloat, z: CGFloat = 0) {
                let n = SCNNode(geometry: SCNBox(width: w, height: h, length: d, chamferRadius: 0.1))
                n.geometry?.materials = [m]
                n.position = v3(x, y, z)
                root.addChildNode(n)
            }
            let toRoad: CGFloat = -side * 4.55
            switch s.landmark {
            case 1:
                // Casa en llamas
                let wall = mat(SKColor(red: 0.30, green: 0.22, blue: 0.18, alpha: 1), shiny: 0.2)
                let roof = mat(SKColor(red: 0.16, green: 0.10, blue: 0.09, alpha: 1), shiny: 0.2)
                let glow = SKColor(red: 1, green: 0.45, blue: 0.08, alpha: 1)
                block(9, 5, 9, wall, y: 2.5)
                block(9.6, 0.8, 9.6, roof, y: 5.4)
                for zz in [-2.5, 2.5] as [CGFloat] {
                    block(0.2, 1.4, 1.6, mat(glow, shiny: 0.2, emission: glow), x: toRoad, y: 2.8, z: zz)
                }
                let fire = SCNParticleSystem()
                fire.birthRate = 55
                fire.particleLifeSpan = 0.9
                fire.particleLifeSpanVariation = 0.4
                fire.particleVelocity = 4.5
                fire.emittingDirection = v3(0, 1, 0)
                fire.spreadingAngle = 28
                fire.emitterShape = SCNBox(width: 6, height: 0.1, length: 6, chamferRadius: 0)
                fire.particleImage = TextureFactory.glowImage()
                fire.particleSize = 1.8
                fire.particleSizeVariation = 0.8
                fire.particleColor = SKColor(red: 1, green: 0.42, blue: 0.05, alpha: 0.9)
                fire.blendMode = .additive
                let fireNode = SCNNode()
                fireNode.position = v3(0, 5.6, 0)
                fireNode.addParticleSystem(fire)
                root.addChildNode(fireNode)
                let smoke = SCNParticleSystem()
                smoke.birthRate = 12
                smoke.particleLifeSpan = 3.2
                smoke.particleVelocity = 3
                smoke.emittingDirection = v3(0, 1, 0)
                smoke.spreadingAngle = 18
                smoke.particleImage = TextureFactory.glowImage()
                smoke.particleSize = 4
                smoke.particleSizeVariation = 1.5
                smoke.particleColor = SKColor(white: 0.18, alpha: 0.55)
                smoke.blendMode = .alpha
                let smokeNode = SCNNode()
                smokeNode.position = v3(0, 7, 0)
                smokeNode.addParticleSystem(smoke)
                root.addChildNode(smokeNode)
            case 2:
                // Hospital: edificio blanco con cruz roja
                let wall = mat(SKColor(white: 0.92, alpha: 1), shiny: 0.3)
                let red = SKColor(red: 0.9, green: 0.1, blue: 0.12, alpha: 1)
                let pane = SKColor(red: 0.55, green: 0.80, blue: 1, alpha: 1)
                block(10, 9, 12, wall, y: 4.5)
                block(0.25, 3.0, 0.9, mat(red, shiny: 0.3, emission: red), x: toRoad, y: 7.3)
                block(0.25, 0.9, 3.0, mat(red, shiny: 0.3, emission: red), x: toRoad, y: 7.3)
                for row in 0..<2 {
                    for col in 0..<3 {
                        block(0.15, 1.1, 1.5, mat(pane, shiny: 0.8, emission: SKColor(red: 0.1, green: 0.18, blue: 0.26, alpha: 1)),
                              x: toRoad, y: 1.8 + CGFloat(row) * 2.2, z: (CGFloat(col) - 1) * 3.4)
                    }
                }
                let text = textNode("HOSPITAL", color: red, size: 1.1)
                text.position = v3(toRoad - side * 0.2, 4.9, 0)
                text.eulerAngles = v3(0, face, 0)
                root.addChildNode(text)
            default:
                // Comisaría: edificio azul con cartel luminoso
                let wall = mat(SKColor(red: 0.20, green: 0.27, blue: 0.42, alpha: 1), shiny: 0.3)
                let blue = SKColor(red: 0.2, green: 0.45, blue: 1, alpha: 1)
                block(10, 7, 12, wall, y: 3.5)
                block(0.25, 1.1, 8, mat(blue, shiny: 0.3, emission: blue), x: toRoad, y: 5.8)
                for col in 0..<3 {
                    block(0.15, 1.2, 1.5, mat(SKColor(white: 0.85, alpha: 1), shiny: 0.8,
                                              emission: SKColor(red: 0.12, green: 0.14, blue: 0.2, alpha: 1)),
                          x: toRoad, y: 2.0, z: (CGFloat(col) - 1) * 3.4)
                }
                let text = textNode("POLICÍA", color: SKColor.white, size: 1.0)
                text.position = v3(toRoad - side * 0.3, 5.8, 0)
                text.eulerAngles = v3(0, face, 0)
                root.addChildNode(text)
            }
            entities.addChildNode(root)
            landmarkNode = root
            landmarkKey = key
        }
        landmarkNode?.position = v3(side * (laneUnits * 2.5 + 7.5), 0, wz(s.landmarkY))
    }

    private func syncExit(_ s: Snapshot3D, k: CGFloat, wz: (CGFloat) -> CGFloat) {
        guard let ey = s.exitY else {
            exitRoot?.removeFromParentNode()
            exitRoot = nil
            exitBuiltFor = -1
            return
        }
        let side: CGFloat = s.exitSide < 0 ? -1 : 1
        let builtKey = s.exitNumber * 100 + (s.exitSide < 0 ? 10 : 0) + (s.exitStation ? 1 : 0)
        if exitRoot == nil || exitBuiltFor != builtKey {
            exitRoot?.removeFromParentNode()
            let root = SCNNode()

            // Carril de salida con chevrones
            let len = (s.exitTop - s.exitBottom) * k
            let strip = SCNPlane(width: laneUnits, height: len)
            let sm = flatMaterial(image: cached("exit-strip") { chevronStripImage() })
            sm.diffuse.wrapT = .repeat
            sm.diffuse.contentsTransform = SCNMatrix4MakeScale(1, SF(len / 6), 1)
            strip.materials = [sm]
            let stripNode = SCNNode(geometry: strip)
            stripNode.eulerAngles = v3(-.pi / 2, 0, 0)
            stripNode.position = v3(side * laneUnits * 2, 0.06, -(s.exitBottom + s.exitTop) / 2 * k)
            root.addChildNode(stripNode)

            // Meta verde
            let gate = SCNBox(width: laneUnits, height: 0.5, length: 0.5, chamferRadius: 0.05)
            gate.materials = [mat(SKColor(red: 0, green: 0.62, blue: 0.40, alpha: 1), shiny: 0.4,
                                  emission: SKColor(red: 0, green: 0.25, blue: 0.15, alpha: 1))]
            let gateNode = SCNNode(geometry: gate)
            gateNode.position = v3(side * laneUnits * 2, 0.25, -s.exitTop * k)
            root.addChildNode(gateNode)

            // Pórtico con el cartel
            let metal = mat(SKColor(white: 0.45, alpha: 1), shiny: 0.5)
            for x in [-8.4, 8.4] as [CGFloat] {
                let post = SCNNode(geometry: SCNCylinder(radius: 0.28, height: 8))
                post.geometry?.materials = [metal]
                post.position = v3(x, 4, 0)
                root.addChildNode(post)
            }
            let beam = SCNNode(geometry: SCNBox(width: 17.5, height: 0.6, length: 0.6, chamferRadius: 0.05))
            beam.geometry?.materials = [metal]
            beam.position = v3(0, 8, 0)
            root.addChildNode(beam)

            let border = SCNNode(geometry: SCNBox(width: 9.6, height: 3.0, length: 0.2, chamferRadius: 0.1))
            border.geometry?.materials = [mat(SKColor.white, shiny: 0.3, emission: SKColor(white: 0.25, alpha: 1))]
            border.position = v3(side * laneUnits * 1.0, 6.2, 0.1)
            root.addChildNode(border)
            let panel = SCNNode(geometry: SCNBox(width: 9.1, height: 2.5, length: 0.2, chamferRadius: 0.08))
            panel.geometry?.materials = [mat(SKColor(red: 0, green: 0.52, blue: 0.34, alpha: 1), shiny: 0.3,
                                              emission: SKColor(red: 0, green: 0.18, blue: 0.10, alpha: 1))]
            panel.position = v3(side * laneUnits * 1.0, 6.2, 0.25)
            root.addChildNode(panel)
            let label = textNode(s.exitStation ? "GASOLINERA" : "SALIDA \(s.exitNumber)", color: SKColor.white, size: s.exitStation ? 1.2 : 1.45)
            label.position = v3(side * laneUnits * 1.0, 6.2, 0.45)
            root.addChildNode(label)

            entities.addChildNode(root)
            exitRoot = root
            exitBuiltFor = builtKey
        }
        exitRoot?.position = v3(0, 0, wz(ey))
    }

    private func syncCamera(_ s: Snapshot3D, playerWX: CGFloat, jump: CGFloat, game: GameScene) {
        let previous = camX
        camX += (playerWX * 0.6 - camX) * 0.14
        let lateral = camX - previous

        // Inclinación hacia el lado del giro y golpe al aterrizar
        camRoll += (max(-0.09, min(0.09, lateral * 0.5)) - camRoll) * 0.18
        let airborne = s.jump > 0.3
        if wasAirborne && s.jump < 0.05 { landKick = 1 }
        wasAirborne = airborne
        landKick *= 0.86

        // A más velocidad, la cámara se acerca y el campo de visión se abre
        let rel = max(0, s.speed / max(1, s.unit) - 380)
        let speedK = min(1, rel / 500)
        let baseY = 6.4 + jump * 0.35 - landKick * 0.55
        let baseZ = 12.5 - 1.6 * speedK

        var pos = v3(camX, baseY, baseZ)
        let kick = reduceFx ? (game.consumeShake() * 0) : game.consumeShake()
        if kick > 0 {
            shakeAmp = max(shakeAmp, 0.28 * min(1.2, kick))
            shakeT = 1
        }
        if shakeT > 0 {
            let a = shakeAmp * shakeT
            pos = v3(camX + CGFloat.random(in: -a...a), baseY + CGFloat.random(in: -a...a), baseZ)
            shakeT = max(0, shakeT - 0.07)
            if shakeT == 0 { shakeAmp = 0 }
        }
        cameraNode.position = pos
        let aim = v3(camX * 0.8 + (playerWX - camX) * 0.3, 1.3 + jump * 0.2, -12)
        aimNode.position = aim
        cameraNode.look(at: aim, up: v3(sin(camRoll), cos(camRoll), 0), localFront: v3(0, 0, -1))

        cameraNode.camera?.fieldOfView = 60 + min(14, rel / 45) + (s.turbo ? 9 : 0)

        // Líneas de velocidad
        let lines = max(0, min(1, (s.speed / max(1, s.unit) - 450) / 400))
        speedPS?.birthRate = reduceFx ? 0 : 150 * lines + (s.turbo ? 160 : 0)
    }

    // MARK: - Textos flotantes

    private func popup(_ text: String, at point: CGPoint, color: SKColor) {
        guard let game else { return }
        let s = game.snapshot3D()
        guard s.laneW > 0 else { return }
        let k = laneUnits / s.laneW
        let cx = s.roadLeft + s.laneW * 2.5
        let node = textNode(text, color: color, size: 0.7)
        node.position = v3((point.x - cx) * k, 3.2, -(point.y - s.playerY) * k)
        node.constraints = [SCNBillboardConstraint()]
        fxRoot.addChildNode(node)
        node.runAction(.sequence([
            .group([.moveBy(x: 0, y: 2.6, z: 0, duration: 0.8), .fadeOut(duration: 0.8)]),
            .removeFromParentNode()
        ]))
    }
}
