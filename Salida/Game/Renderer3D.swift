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
/// Carrocerías de turismo: perfil lateral (x hacia delante, y altura), cabina, cristales y lunas inclinadas.
private struct CarShape {
    let body: [(CGFloat, CGFloat)]
    let cabin: [(CGFloat, CGFloat)]
    let glass: [(CGFloat, CGFloat)]
    /// Parabrisas y luneta: (x bajo, y bajo, x alto, y alto)
    let front: (CGFloat, CGFloat, CGFloat, CGFloat)
    let rear: (CGFloat, CGFloat, CGFloat, CGFloat)
    let roofY: CGFloat
    let rails: Bool
}

private let carShapes: [CarShape] = [
    // 0 berlina
    CarShape(body: [(-0.5, 0.32), (-0.5, 0.60), (-0.485, 0.88), (-0.40, 0.95), (-0.10, 0.98), (0.18, 0.98), (0.38, 0.90), (0.48, 0.78), (0.5, 0.60), (0.5, 0.32)],
             cabin: [(-0.31, 0.92), (-0.18, 1.38), (-0.06, 1.52), (0.06, 1.52), (0.21, 1.02), (0.24, 0.92)],
             glass: [(-0.29, 0.97), (-0.175, 1.36), (-0.07, 1.47), (0.05, 1.47), (0.185, 1.05), (0.21, 0.97)],
             front: (0.21, 1.02, 0.06, 1.52), rear: (-0.31, 0.92, -0.18, 1.38), roofY: 1.52, rails: false),
    // 1 compacto de portón
    CarShape(body: [(-0.5, 0.32), (-0.5, 0.64), (-0.48, 0.90), (-0.32, 0.97), (0.0, 0.98), (0.20, 0.97), (0.38, 0.90), (0.48, 0.76), (0.5, 0.60), (0.5, 0.32)],
             cabin: [(-0.41, 0.92), (-0.37, 1.42), (-0.29, 1.56), (0.04, 1.56), (0.20, 1.06), (0.25, 0.92)],
             glass: [(-0.395, 0.97), (-0.355, 1.38), (-0.28, 1.49), (0.035, 1.49), (0.185, 1.08), (0.22, 0.97)],
             front: (0.22, 1.02, 0.04, 1.55), rear: (-0.41, 0.96, -0.37, 1.42), roofY: 1.56, rails: false),
    // 2 SUV
    CarShape(body: [(-0.5, 0.34), (-0.5, 0.70), (-0.49, 1.00), (-0.42, 1.08), (-0.08, 1.10), (0.20, 1.08), (0.38, 0.98), (0.48, 0.82), (0.5, 0.62), (0.5, 0.34)],
             cabin: [(-0.40, 1.04), (-0.36, 1.64), (-0.30, 1.72), (0.07, 1.72), (0.22, 1.56), (0.28, 1.06)],
             glass: [(-0.38, 1.10), (-0.345, 1.58), (-0.29, 1.66), (0.06, 1.66), (0.20, 1.52), (0.255, 1.10)],
             front: (0.255, 1.10, 0.06, 1.66), rear: (-0.38, 1.10, -0.345, 1.58), roofY: 1.72, rails: true),
    // 3 familiar
    CarShape(body: [(-0.5, 0.32), (-0.5, 0.64), (-0.48, 0.92), (-0.32, 0.97), (0.0, 0.98), (0.20, 0.97), (0.38, 0.90), (0.48, 0.76), (0.5, 0.60), (0.5, 0.32)],
             cabin: [(-0.46, 0.93), (-0.44, 1.46), (-0.37, 1.54), (0.04, 1.54), (0.20, 1.04), (0.25, 0.93)],
             glass: [(-0.445, 0.98), (-0.425, 1.40), (-0.36, 1.48), (0.035, 1.48), (0.185, 1.06), (0.22, 0.98)],
             front: (0.22, 1.02, 0.04, 1.53), rear: (-0.45, 0.96, -0.43, 1.44), roofY: 1.54, rails: true),
    // 4 deportivo
    CarShape(body: [(-0.5, 0.30), (-0.5, 0.56), (-0.47, 0.78), (-0.36, 0.86), (0.08, 0.86), (0.30, 0.80), (0.46, 0.68), (0.5, 0.54), (0.5, 0.30)],
             cabin: [(-0.26, 0.82), (-0.12, 1.24), (-0.01, 1.32), (0.10, 1.30), (0.26, 0.86), (0.29, 0.82)],
             glass: [(-0.245, 0.87), (-0.115, 1.20), (-0.01, 1.27), (0.09, 1.25), (0.24, 0.90), (0.265, 0.87)],
             front: (0.26, 0.88, 0.10, 1.30), rear: (-0.26, 0.84, -0.12, 1.24), roofY: 1.32, rails: false)
]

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
    private var shoulderLines: [(rs: SCNNode, rd: SCNNode, ls: SCNNode, ld: SCNNode)] = []
    private var lensNode: SCNNode?
    private var damageSmoke: SCNParticleSystem?
    private var lastHurtCount = 0
    private var dentCount = 0
    private var playerDims = CGSize(width: 1.8, height: 4)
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
    private var profileCache: [String: SCNGeometry] = [:]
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
        ps.particleSize = 0.035
        ps.stretchFactor = 1.8
        ps.particleColor = SKColor(white: 1, alpha: 0.12)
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

    /// Mosaico de calzada: asfalto con grano fino, manchas, grietas, juntas, líneas desgastadas y bordillos.
    private func roadTileImage(style: StageStyle, seed: UInt64) -> CGImage? {
        let ppu: CGFloat = 32
        let W: CGFloat = 24
        let H = tileLength
        return TextureFactory.render(size: CGSize(width: W * ppu, height: H * ppu), scale: 1) { ctx in
            var g = SplitMix64(seed: seed)
            func rnd() -> CGFloat { CGFloat(Double.random(in: 0..<1, using: &g)) }
            func px(_ worldX: CGFloat) -> CGFloat { (worldX + 12) * ppu }
            let hp = H * ppu
            let space = CGColorSpaceCreateDeviceRGB()
            ctx.setShouldAntialias(true)

            // Franjas de hierba a los lados, asfalto y arcenes a ambos lados
            ctx.setFillColor(style.grass.cg)
            ctx.fill(CGRect(x: 0, y: 0, width: W * ppu, height: hp))
            ctx.setFillColor(style.asphalt.cg)
            ctx.fill(CGRect(x: px(-10.5), y: 0, width: 18 * ppu, height: hp))
            ctx.setFillColor(style.asphalt.shade(1.45).cg)
            ctx.fill(CGRect(x: px(4.5), y: 0, width: 3 * ppu, height: hp))
            ctx.fill(CGRect(x: px(-10.5), y: 0, width: 3 * ppu, height: hp))

            // Manchas grandes y suaves (asfalto más claro u oscuro por tramos)
            for _ in 0..<80 {
                let cx = px(-10.4) + rnd() * 17.8 * ppu
                let cy = rnd() * hp
                let rad = (0.8 + rnd() * 2.2) * ppu
                let light = rnd() < 0.5
                let a: CGFloat = 0.05 + rnd() * 0.05
                let colors = [CGColor(gray: light ? 1 : 0, alpha: a), CGColor(gray: light ? 1 : 0, alpha: 0)] as CFArray
                guard let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) else { continue }
                for dy in [-hp, 0, hp] {
                    let c = CGPoint(x: cx, y: cy + dy)
                    ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: rad, options: [])
                }
            }

            // Huellas de neumático suaves (varias capas para difuminar el borde)
            for lane in 0..<5 {
                let c = CGFloat(lane - 2) * 3
                for off in [-0.75, 0.75] {
                    for (wd, al) in [(0.62, 0.025), (0.44, 0.03), (0.26, 0.035)] as [(CGFloat, CGFloat)] {
                        ctx.setFillColor(CGColor(gray: 0, alpha: al))
                        ctx.fill(CGRect(x: px(c + CGFloat(off)) - wd / 2 * ppu, y: 0, width: wd * ppu, height: hp))
                    }
                }
            }

            // Parches de reparación
            for _ in 0..<5 {
                let w = (0.8 + rnd() * 1.6) * ppu
                let h = (0.6 + rnd() * 1.4) * ppu
                let x = px(-10) + rnd() * 16 * ppu
                let y = rnd() * (hp - h)
                ctx.setFillColor(CGColor(gray: rnd() < 0.5 ? 0 : 0.7, alpha: 0.06))
                ctx.fill(CGRect(x: x, y: y, width: w, height: h))
            }

            // Grano fino (puntos de 1 px) y gravilla clara
            ctx.setShouldAntialias(false)
            let fine = Int(W * H * ppu * ppu / 16)
            for _ in 0..<fine {
                let x = px(-10.5) + rnd() * 18 * ppu
                let y = rnd() * hp
                let light = rnd() < 0.45
                let a = 0.04 + rnd() * 0.09
                ctx.setFillColor(light ? CGColor(gray: 1, alpha: a) : CGColor(gray: 0, alpha: a * 1.3))
                ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
            let grit = Int(W * H * ppu * ppu / 140)
            for _ in 0..<grit {
                let x = px(-10.5) + rnd() * 18 * ppu
                let y = rnd() * hp
                ctx.setFillColor(CGColor(gray: 0.85, alpha: 0.12 + rnd() * 0.14))
                ctx.fill(CGRect(x: x, y: y, width: 1 + CGFloat(Int(rnd() * 1.6)), height: 1))
            }
            ctx.setShouldAntialias(true)

            // Grietas rellenas de alquitrán
            ctx.setStrokeColor(CGColor(gray: 0.02, alpha: 0.5))
            ctx.setLineWidth(1.1)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            for _ in 0..<9 {
                var x = px(-10) + rnd() * 16 * ppu
                var y = rnd() * hp * 0.9
                ctx.move(to: CGPoint(x: x, y: y))
                for _ in 0..<(8 + Int(rnd() * 8)) {
                    x += (rnd() - 0.5) * 0.35 * ppu
                    y += (0.05 + rnd() * 0.22) * ppu
                    ctx.addLine(to: CGPoint(x: x, y: y))
                }
                ctx.strokePath()
            }

            // Junta de dilatación entre losas (en el borde del mosaico)
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.35))
            ctx.fill(CGRect(x: px(-10.5), y: 0, width: 18 * ppu, height: 2))
            ctx.fill(CGRect(x: px(-10.5), y: hp - 2, width: 18 * ppu, height: 2))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.05))
            ctx.fill(CGRect(x: px(-10.5), y: 2, width: 18 * ppu, height: 2))

            // Bordillos rojiblancos con sombra
            for k in 0..<Int(H / 3) {
                let red = k % 2 == 0
                ctx.setFillColor(red ? CGColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1) : CGColor(gray: 0.95, alpha: 1))
                let y = CGFloat(k) * 3 * ppu
                ctx.fill(CGRect(x: px(-11.5), y: y, width: ppu, height: 3 * ppu))
                ctx.fill(CGRect(x: px(7.5), y: y, width: ppu, height: 3 * ppu))
            }
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.22))
            ctx.fill(CGRect(x: px(-10.5) - 0.18 * ppu, y: 0, width: 0.18 * ppu, height: hp))
            ctx.fill(CGRect(x: px(7.5) - 0.18 * ppu, y: 0, width: 0.18 * ppu, height: hp))

            // Líneas continuas (borde izquierdo, arcén y borde derecho) y discontinuas
            let lw = 0.22 * ppu
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
            // Las líneas junto al arcén (-7.5 y 4.5) se dibujan aparte: continuas o discontinuas según el arcén esté abierto.
            for wx in [-10.5, 7.5] as [CGFloat] {
                ctx.fill(CGRect(x: px(wx) - lw / 2, y: 0, width: lw, height: hp))
            }
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.9))
            for wx in [-4.5, -1.5, 1.5] as [CGFloat] {
                var y: CGFloat = 0
                while y < H {
                    ctx.fill(CGRect(x: px(wx) - lw / 2, y: y * ppu, width: lw, height: 3 * ppu))
                    y += 6
                }
            }
            // Desgaste de la pintura
            ctx.setShouldAntialias(false)
            for wx in [-10.5, -7.5, -4.5, -1.5, 1.5, 4.5, 7.5] as [CGFloat] {
                for _ in 0..<260 {
                    ctx.setFillColor(CGColor(gray: 0.12, alpha: 0.10 + rnd() * 0.25))
                    ctx.fill(CGRect(x: px(wx) - lw / 2 + rnd() * lw, y: rnd() * hp, width: 1, height: 1 + CGFloat(Int(rnd() * 3))))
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
        roadMat.diffuse.mipFilter = .linear
        roadMat.diffuse.minificationFilter = .linear
        roadMat.diffuse.magnificationFilter = .linear
        roadMat.diffuse.maxAnisotropy = 8
        roadMaterial = roadMat
        let grassMat = flatMaterial(image: cached("grass-\(styleIndex)") { grassImage(style: s.style, seed: seed &+ 7) })
        grassMat.lightingModel = .lambert
        grassMat.writesToDepthBuffer = true
        grassMat.diffuse.wrapS = .repeat
        grassMat.diffuse.wrapT = .repeat
        grassMat.diffuse.contentsTransform = SCNMatrix4MakeScale(12, 2.4, 1)

        tilesRoot.childNodes.forEach { $0.removeFromParentNode() }
        tiles.removeAll()
        shoulderLines.removeAll()
        let roadPlane = SCNPlane(width: 24, height: tileLength)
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
                grass.position = v3(side * (12 + 30), -0.03, 0)
                tile.addChildNode(grass)
            }
            // Líneas junto al arcén: continua cuando el arcén está cerrado, discontinua cuando se abre como carril
            func edgeLine(_ x: CGFloat, dashed: Bool) -> SCNNode {
                let plane = SCNPlane(width: 0.22, height: tileLength)
                let m = flatMaterial(image: dashed ? cached("edgeDash") { TextureFactory.dashLineImage() }
                                                   : cached("edgeSolid") { TextureFactory.solidLineImage() })
                m.writesToDepthBuffer = true
                if dashed {
                    m.diffuse.wrapT = .repeat
                    m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, tileLength / 6, 1)
                }
                plane.materials = [m]
                let n = SCNNode(geometry: plane)
                n.eulerAngles = v3(-.pi / 2, 0, 0)
                n.position = v3(x, 0.02, 0)
                n.isHidden = dashed
                tile.addChildNode(n)
                return n
            }
            shoulderLines.append((edgeLine(4.5, dashed: false), edgeLine(4.5, dashed: true),
                                  edgeLine(-7.5, dashed: false), edgeLine(-7.5, dashed: true)))
            tilesRoot.addChildNode(tile)
            tiles.append(tile)
        }

        buildTrees(style: s.style, seed: seed)
        buildSky(style: s.style, seed: seed)
        applyWeather(s)
    }

    /// Túnel: paredes, techo y lámparas que pasan. Aparece y desaparece con un fundido.
    private func buildTunnel() {
        let roadW = laneUnits * 7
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
        func r() -> CGFloat { CGFloat(Double.random(in: 0..<1, using: &g)) }
        let trunkMat = mat(SKColor(red: 0.30, green: 0.20, blue: 0.12, alpha: 1), shiny: 0.1)
        let conifer = ["Nieve", "Montaña", "Campo"].contains(style.name)
        let desert = style.name == "Desierto"
        let cactusMat = mat(SKColor(red: 0.26, green: 0.46, blue: 0.24, alpha: 1), shiny: 0.2)
        let rockMat = mat(SKColor(red: 0.45, green: 0.38, blue: 0.30, alpha: 1), shiny: 0.1)

        func cyl(_ rad: CGFloat, _ h: CGFloat, _ m: SCNMaterial, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat = 0) -> SCNNode {
            let n = SCNNode(geometry: SCNCylinder(radius: rad, height: h))
            n.geometry?.materials = [m]
            n.position = v3(x, y, z)
            return n
        }
        /// Copa: planos cruzados con la textura pintada (más un plano horizontal en los frondosos).
        func crownMat(_ key: String, _ base: RGB, conifer: Bool, snow: Bool, seed: UInt64) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .lambert
            m.diffuse.contents = cached(key) { TextureFactory.crownImage(base: base, conifer: conifer, snow: snow, seed: seed) }
            m.diffuse.mipFilter = .linear
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            return m
        }
        func crown(width: CGFloat, height: CGFloat, y: CGFloat, _ m: SCNMaterial, flat: Bool) -> SCNNode {
            let node = SCNNode()
            for k in 0..<3 {
                let plane = SCNNode(geometry: SCNPlane(width: width, height: height))
                plane.geometry?.materials = [m]
                plane.eulerAngles = v3(0, CGFloat(k) * .pi / 3, 0)
                node.addChildNode(plane)
            }
            if flat {
                let top = SCNNode(geometry: SCNPlane(width: width * 0.78, height: width * 0.78))
                top.geometry?.materials = [m]
                top.eulerAngles = v3(-.pi / 2, 0, 0)
                top.position = v3(0, height * 0.06, 0)
                node.addChildNode(top)
            }
            node.position = v3(0, y, 0)
            return node
        }
        let snowy = style.name == "Nieve"
        let crownMats: [SCNMaterial] = (0..<3).map { v in
            crownMat("crown-b-\(style.name)-\(v)", style.deco.shade([1.3, 1.0, 0.8][v]), conifer: false, snow: false, seed: UInt64(40 + v))
        }
        let coniferMat = crownMat("crown-c-\(style.name)", style.deco.shade(1.15), conifer: true, snow: snowy, seed: 7)

        func arm(_ rad: CGFloat, _ len: CGFloat, _ m: SCNMaterial, _ x: CGFloat, _ y: CGFloat) -> SCNNode {
            let n = cyl(rad, len, m, x, y)
            n.eulerAngles = v3(0, 0, .pi / 2)
            return n
        }
        func ball(_ rad: CGFloat, _ m: SCNMaterial, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat, sy: CGFloat = 1) -> SCNNode {
            let n = SCNNode(geometry: SCNSphere(radius: rad))
            n.geometry?.materials = [m]
            n.position = v3(x, y, z)
            n.scale = v3(1, sy, 1)
            return n
        }

        for i in 0..<44 {
            let side: CGFloat = i % 2 == 0 ? -1 : 1
            let x = side * (r() * 22 + (side < 0 ? 13.5 : 10.5))
            let z0 = r() * treePeriod
            let sc = 0.8 + r() * 1.0
            let tree = SCNNode()
            if desert {
                if i % 3 == 0 {
                    tree.addChildNode(ball(1.1, rockMat, 0, 0.5, 0, sy: 0.65))
                    tree.addChildNode(ball(0.7, rockMat, 0.9, 0.3, 0.3, sy: 0.6))
                } else {
                    tree.addChildNode(cyl(0.35, 3.0, cactusMat, 0, 1.5))
                    tree.addChildNode(cyl(0.22, 1.1, cactusMat, 0.75, 1.9))
                    tree.addChildNode(arm(0.22, 0.8, cactusMat, 0.4, 1.5))
                    tree.addChildNode(cyl(0.2, 0.9, cactusMat, -0.7, 2.1))
                    tree.addChildNode(arm(0.2, 0.7, cactusMat, -0.4, 1.7))
                }
            } else if conifer && i % 4 != 0 {
                tree.addChildNode(cyl(0.2, 1.0, trunkMat, 0, 0.5))
                tree.addChildNode(crown(width: 4.2, height: 6.4, y: 3.5, coniferMat, flat: false))
            } else if i % 7 == 3 {
                tree.addChildNode(crown(width: 2.6, height: 1.9, y: 0.95, crownMats[i % 3], flat: true))
            } else {
                let trunk = SCNNode(geometry: SCNCone(topRadius: 0.17, bottomRadius: 0.34, height: 2.8))
                trunk.geometry?.materials = [trunkMat]
                trunk.position = v3(0, 1.4, 0)
                tree.addChildNode(trunk)
                tree.addChildNode(crown(width: 5.6, height: 5.0, y: 4.0, crownMats[i % 3], flat: true))
            }
            tree.scale = v3(sc, sc, sc)
            tree.eulerAngles = v3(0, r() * 6, 0)
            tree.position = v3(x, 0, 0)
            treesRoot.addChildNode(tree)
            trees.append((tree, z0))
        }

        // Quitamiedos continuos a ambos lados
        let railMat = mat(SKColor(white: 0.74, alpha: 1), shiny: 0.8)
        let postMat = mat(SKColor(white: 0.32, alpha: 1), shiny: 0.3)
        for side in [-1.0, 1.0] as [CGFloat] {
            for k in 0..<12 {
                let seg = SCNNode()
                let rail = SCNNode(geometry: SCNBox(width: 0.1, height: 0.34, length: 7.85, chamferRadius: 0.05))
                rail.geometry?.materials = [railMat]
                rail.position = v3(0, 0.78, 0)
                seg.addChildNode(rail)
                let post = SCNNode(geometry: SCNBox(width: 0.14, height: 0.85, length: 0.14, chamferRadius: 0))
                post.geometry?.materials = [postMat]
                post.position = v3(0, 0.42, -3.9)
                seg.addChildNode(post)
                seg.position = v3(side > 0 ? 9.6 : -12.2, 0, 0)
                treesRoot.addChildNode(seg)
                trees.append((seg, CGFloat(k) * 8))
            }
        }

        // Farolas (con la cabeza luminosa) y señales de tráfico
        let poleMat = mat(SKColor(white: 0.45, alpha: 1), shiny: 0.4)
        let lampGlow = SKColor(red: 1, green: 0.88, blue: 0.55, alpha: 1)
        let lampMat = mat(lampGlow, shiny: 0.5, emission: SKColor(red: 0.55, green: 0.48, blue: 0.28, alpha: 1))
        for side in [-1.0, 1.0] as [CGFloat] {
            for k in 0..<4 {
                let lamp = SCNNode()
                lamp.addChildNode(cyl(0.12, 7, poleMat, 0, 3.5))
                let arm = SCNNode(geometry: SCNBox(width: 2.4, height: 0.12, length: 0.12, chamferRadius: 0))
                arm.geometry?.materials = [poleMat]
                arm.position = v3(-side * 1.2, 7, 0)
                lamp.addChildNode(arm)
                let head = SCNNode(geometry: SCNBox(width: 0.9, height: 0.16, length: 0.45, chamferRadius: 0.05))
                head.geometry?.materials = [lampMat]
                head.position = v3(-side * 2.3, 6.92, 0)
                lamp.addChildNode(head)
                lamp.position = v3(side > 0 ? 10.6 : -13.4, 0, 0)
                treesRoot.addChildNode(lamp)
                trees.append((lamp, CGFloat(k) * 24 + (side > 0 ? 12 : 0)))
            }
        }
        let signBlue = mat(SKColor(red: 0.10, green: 0.30, blue: 0.70, alpha: 1), shiny: 0.3,
                           emission: SKColor(red: 0.02, green: 0.06, blue: 0.14, alpha: 1))
        let signWhite = mat(SKColor.white, shiny: 0.3, emission: SKColor(white: 0.2, alpha: 1))
        for k in 0..<3 {
            let side: CGFloat = k % 2 == 0 ? 1 : -1
            let sign = SCNNode()
            sign.addChildNode(cyl(0.1, 3.4, poleMat, -0.8, 1.7))
            sign.addChildNode(cyl(0.1, 3.4, poleMat, 0.8, 1.7))
            let frame = SCNNode(geometry: SCNBox(width: 2.6, height: 1.7, length: 0.1, chamferRadius: 0.05))
            frame.geometry?.materials = [signWhite]
            frame.position = v3(0, 3.6, 0)
            sign.addChildNode(frame)
            let face = SCNNode(geometry: SCNBox(width: 2.35, height: 1.45, length: 0.12, chamferRadius: 0.03))
            face.geometry?.materials = [signBlue]
            face.position = v3(0, 3.6, 0.02)
            sign.addChildNode(face)
            sign.position = v3(side > 0 ? 11.4 : -14.2, 0, 0)
            treesRoot.addChildNode(sign)
            trees.append((sign, CGFloat(k) * 32 + 9))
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
        lensNode?.removeFromParentNode()
        lensNode = nil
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
            // Gotas pegadas a la lente de la cámara
            let drops = SCNParticleSystem()
            drops.birthRate = 9
            drops.particleLifeSpan = 2.4
            drops.particleLifeSpanVariation = 1.0
            drops.particleVelocity = 0
            drops.acceleration = v3(0, -0.05, 0)
            drops.emitterShape = SCNPlane(width: 2.2, height: 1.2)
            drops.particleImage = TextureFactory.glowImage()
            drops.particleSize = 0.035
            drops.particleSizeVariation = 0.025
            drops.particleColor = SKColor(red: 0.85, green: 0.92, blue: 1, alpha: 0.5)
            drops.blendMode = .alpha
            drops.isLocal = true
            let lens = SCNNode()
            lens.position = v3(0, 0, -1.0)
            lens.addParticleSystem(drops)
            cameraNode.addChildNode(lens)
            lensNode = lens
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
                              emergency: Bool = false, taxi: Bool = false, service: Int = -1, variant: Int = 0, style: Int = 0) -> SCNNode {
        let root = SCNNode()
        // Las patrullas de los Mossos son siempre SUV.
        let carStyle = service == 1 ? 2 : abs(style) % carShapes.count
        let carRoofY = carShapes[carStyle].roofY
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

        /// Lámina inclinada (parabrisas y luneta): tilt negativo = el borde trasero sube.
        func slab(_ sw: CGFloat, _ th: CGFloat, _ len: CGFloat, tilt: CGFloat, y: CGFloat, z: CGFloat, _ m: SCNMaterial) {
            let n = SCNNode(geometry: SCNBox(width: sw, height: th, length: len, chamferRadius: 0.01))
            n.geometry?.materials = [m]
            n.position = v3(0, y, z)
            n.eulerAngles = v3(tilt, 0, 0)
            root.addChildNode(n)
        }

        let wheelZs: [CGFloat]
        switch kind {
        case .car:
            func P(_ pts: [(CGFloat, CGFloat)]) -> [CGPoint] { pts.map { CGPoint(x: $0.0 * l, y: $0.1) } }
            let sh = carShapes[carStyle]
            let ck = "car\(carStyle)-\(Int(l * 20))-\(Int(w * 20))"
            if let paintGeo = CarMeshes.geometry(style: carStyle, glass: false),
               let glassGeo = CarMeshes.geometry(style: carStyle, glass: true) {
                // Carrocería suavizada: pintura y cristales con pilares A, B y C
                paintGeo.materials = [bodyMat]
                glassGeo.materials = [glass]
                for g in [paintGeo, glassGeo] {
                    let meshNode = SCNNode(geometry: g)
                    meshNode.scale = v3(w, 1, l)
                    root.addChildNode(meshNode)
                }
            } else {
            root.addChildNode(profileNode(ck + "b", P(sh.body), width: w, chamfer: 0.06, bodyMat))
            root.addChildNode(profileNode(ck + "c", P(sh.cabin), width: w * 0.88, chamfer: 0.04, bodyDark))
            // Ventanillas laterales (más anchas que la cabina para asomar por los lados)
            root.addChildNode(profileNode(ck + "g", P(sh.glass), width: w * 0.9, chamfer: 0, glass))
            // Parabrisas y luneta inclinados según la carrocería
            let f = sh.front
            slab(w * 0.80, 0.05, hypot((f.0 - f.2) * l, f.3 - f.1) + 0.02, tilt: -atan2(f.3 - f.1, (f.0 - f.2) * l),
                 y: (f.1 + f.3) / 2, z: -(f.0 + f.2) / 2 * l, glass)
            let r = sh.rear
            slab(w * 0.80, 0.05, hypot((r.2 - r.0) * l, r.3 - r.1) + 0.02, tilt: atan2(r.3 - r.1, (r.2 - r.0) * l),
                 y: (r.1 + r.3) / 2, z: -(r.0 + r.2) / 2 * l, glass)
            }
            // Franja lateral de color
            box(w * 1.006, 0.06, l * 0.74, 0, accentMat, y: 0.60)
            // Barras de techo y antena de aleta de tiburón
            let trim = mat(SKColor(white: 0.10, alpha: 1), shiny: 0.4)
            if sh.rails {
                for sx in [-1.0, 1.0] as [CGFloat] {
                    box(0.06, 0.07, l * 0.46, 0.02, trim, y: sh.roofY + 0.05, z: l * 0.05, x: sx * w * 0.36)
                }
            }
            box(0.08, 0.13, 0.26, 0.03, trim, y: sh.roofY + 0.06, z: l * 0.16)
            wheelZs = [-l * 0.30, l * 0.30]
        case .van:
            func P(_ pts: [(CGFloat, CGFloat)]) -> [CGPoint] { pts.map { CGPoint(x: $0.0 * l, y: $0.1) } }
            let vk = "van-\(Int(l * 20))-\(Int(w * 20))"
            if let vanPaint = CarMeshes.geometry(style: CarMeshes.vanIndex, glass: false),
               let vanGlass = CarMeshes.geometry(style: CarMeshes.vanIndex, glass: true) {
                // Furgoneta suavizada: cabina inclinada, ventanillas y parabrisas
                vanPaint.materials = [bodyMat]
                vanGlass.materials = [glass]
                for g in [vanPaint, vanGlass] {
                    let vn = SCNNode(geometry: g)
                    vn.scale = v3(w, 1, l)
                    root.addChildNode(vn)
                }
            } else {
            root.addChildNode(profileNode(vk + "b", P([(-0.5, 0.34), (-0.5, 2.05), (-0.47, 2.25), (-0.38, 2.30), (0.02, 2.30), (0.10, 2.2),
                                                      (0.27, 1.35), (0.32, 1.12), (0.46, 1.05), (0.5, 0.90), (0.5, 0.34)]),
                                          width: w * 0.96, chamfer: 0.08, bodyMat))
            root.addChildNode(profileNode(vk + "g", P([(-0.04, 2.12), (0.09, 2.14), (0.255, 1.40), (-0.04, 1.40)]),
                                          width: w * 0.985, chamfer: 0, glass))
            slab(w * 0.86, 0.05, hypot(l * 0.17, 0.85) + 0.02, tilt: -atan2(0.85, l * 0.17), y: 1.78, z: -l * 0.185, glass)
            }
            box(w * 0.97, 0.12, l * 0.82, 0, accentMat, y: 1.0, z: l * 0.05)
            wheelZs = [-l * 0.30, l * 0.28]
        case .truck:
            box(w * 0.96, 0.7, l, 0.15, bodyDark, y: 0.78)
            if let cabPaint = CarMeshes.geometry(style: CarMeshes.cabIndex, glass: false),
               let cabGlass = CarMeshes.geometry(style: CarMeshes.cabIndex, glass: true) {
                // Cabina suavizada con parabrisas inclinado y ventanillas laterales
                cabPaint.materials = [bodyMat]
                cabGlass.materials = [glass]
                for g in [cabPaint, cabGlass] {
                    let cn = SCNNode(geometry: g)
                    cn.scale = v3(w, 1, l * 0.26)
                    cn.position = v3(0, 0, -l * 0.35)
                    root.addChildNode(cn)
                }
            } else {
                box(w * 0.92, 1.4, l * 0.2, 0.18, bodyMat, y: 1.5, z: -l * 0.38)
                box(w * 0.80, 0.5, l * 0.12, 0.1, glass, y: 1.85, z: -l * 0.45)
            }
            box(w * 0.98, 2.2, l * 0.72, 0.1, service == 2 ? bodyMat : mat(SKColor(white: 0.9, alpha: 1), shiny: 0.4), y: 1.9, z: l * 0.14)
            if service == 2 {
                // Escalera amarilla sobre el techo del camión de bomberos
                let ladder = mat(SKColor(red: 0.98, green: 0.80, blue: 0.10, alpha: 1), shiny: 0.5)
                for lx in [-0.22, 0.22] as [CGFloat] {
                    box(0.07, 0.1, l * 0.66, 0.02, ladder, y: 3.08, z: l * 0.14, x: lx * w)
                }
                for i in 0..<9 {
                    box(w * 0.5, 0.05, 0.07, 0.01, ladder, y: 3.08, z: l * 0.14 - l * 0.3 + l * 0.075 * CGFloat(i))
                }
            }
            box(w, 0.28, l * 0.72, 0, accentMat, y: 1.55, z: l * 0.14)
            // Detalles de cabina: parrilla, paragolpes, visera, retrovisores, chimenea y faldillas
            let tdark = mat(SKColor(white: 0.06, alpha: 1), shiny: 0.4)
            let chrome = mat(SKColor(white: 0.75, alpha: 1), shiny: 0.9)
            box(w * 0.70, 0.55, 0.06, 0.02, tdark, y: 1.15, z: -l * 0.483)
            box(w * 0.40, 0.06, 0.07, 0.01, chrome, y: 1.30, z: -l * 0.488)
            box(w * 0.96, 0.18, 0.22, 0.05, tdark, y: 0.55, z: -l * 0.495)
            box(w * 0.90, 0.08, 0.5, 0.02, bodyDark, y: 2.26, z: -l * 0.37)
            for sx in [-1.0, 1.0] as [CGFloat] {
                box(0.10, 0.60, 0.14, 0.02, tdark, y: 1.85, z: -l * 0.30, x: sx * (w / 2 + 0.10))
                box(0.04, 0.5, 0.30, 0.01, tdark, y: 0.40, z: l * 0.46, x: sx * w * 0.44)
            }
            let stack = SCNNode(geometry: SCNCylinder(radius: 0.07, height: 1.7))
            stack.geometry?.materials = [chrome]
            stack.position = v3(w * 0.5 + 0.02, 2.15, -l * 0.25)
            root.addChildNode(stack)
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
            let suit = mat(service == 1 ? SKColor(red: 0.07, green: 0.10, blue: 0.22, alpha: 1) : SKColor(white: 0.14, alpha: 1), shiny: 0.4)
            box(w * 0.5, 0.5, l * 0.80, 0.18, bodyMat, y: 0.75)
            box(w * 0.5, 0.34, l * 0.20, 0.12, accentMat, y: 1.05, z: -l * 0.08)
            box(w * 0.95, 0.75, l * 0.24, 0.2, suit, y: 1.5, z: l * 0.12)
            let helmet = SCNNode(geometry: SCNSphere(radius: 0.3))
            helmet.geometry?.materials = [mat(service == 1 ? SKColor(white: 0.97, alpha: 1) : body.shade(1.3).sk, shiny: 0.9)]
            helmet.position = v3(0, 2.15, l * 0.06)
            root.addChildNode(helmet)
            box(w * 1.15, 0.08, 0.1, 0.03, wheelMat, y: 1.3, z: -l * 0.30)
            // Motor, escape cromado, guardabarros, retrovisores y carenado delantero
            let chromeB = mat(SKColor(white: 0.80, alpha: 1), shiny: 0.9)
            box(w * 0.42, 0.36, l * 0.22, 0.06, mat(SKColor(white: 0.12, alpha: 1), shiny: 0.5), y: 0.55, z: -l * 0.02)
            let pipe = SCNNode(geometry: SCNCylinder(radius: 0.075, height: l * 0.46))
            pipe.geometry?.materials = [chromeB]
            pipe.eulerAngles = v3(.pi / 2, 0, 0)
            pipe.position = v3(w * 0.30, 0.48, l * 0.17)
            root.addChildNode(pipe)
            box(0.2, 0.2, 0.12, 0.05, mat(SKColor(white: 0.06, alpha: 1), shiny: 0.4), y: 0.48, z: l * 0.41, x: w * 0.30)
            box(w * 0.32, 0.08, l * 0.20, 0.03, bodyMat, y: 0.95, z: -l * 0.34)
            box(w * 0.34, 0.07, l * 0.20, 0.03, bodyMat, y: 0.90, z: l * 0.42)
            box(w * 0.44, 0.5, l * 0.14, 0.1, bodyMat, y: 1.10, z: -l * 0.30)
            if service != 1 && abs(style) % 3 == 1 {
                // Moto de carretera: baúl trasero y pantalla
                box(w * 0.5, 0.36, l * 0.20, 0.06, accentMat, y: 1.0, z: l * 0.40)
                box(w * 0.62, 0.55, 0.04, 0.02, mat(SKColor(red: 0.6, green: 0.75, blue: 0.9, alpha: 1), shiny: 1), y: 1.75, z: -l * 0.28)
            }
            for sx in [-1.0, 1.0] as [CGFloat] {
                box(0.14, 0.09, 0.05, 0.02, chromeB, y: 1.48, z: -l * 0.27, x: sx * w * 0.64)
                box(0.03, 0.2, 0.03, 0.01, chromeB, y: 1.38, z: -l * 0.27, x: sx * w * 0.58)
            }
            if service == 1 {
                // Moto policial: parabrisas alto, maletas laterales blancas y distintivo azul
                box(w * 0.7, 0.6, 0.04, 0.02, mat(SKColor(red: 0.6, green: 0.75, blue: 0.9, alpha: 1), shiny: 1), y: 1.72, z: -l * 0.28)
                let caseMat = mat(SKColor(white: 0.95, alpha: 1), shiny: 0.5)
                for sx in [-1.0, 1.0] as [CGFloat] {
                    box(0.3, 0.55, l * 0.26, 0.05, caseMat, y: 1.05, z: l * 0.34, x: sx * w * 0.5)
                }
                // Baúl trasero blanco con piloto rojo, como las motos de los Mossos
                box(w * 0.55, 0.34, l * 0.20, 0.06, caseMat, y: 1.0, z: l * 0.40)
                let tailRed = SKColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1)
                box(w * 0.40, 0.12, 0.04, 0.02, mat(tailRed, shiny: 0.5, emission: tailRed), y: 1.0, z: l * 0.505)
                // Casco blanco con banda roja y visera oscura
                let band = SCNNode(geometry: SCNTorus(ringRadius: 0.30, pipeRadius: 0.035))
                band.geometry?.materials = [mat(SKColor(red: 0.82, green: 0.10, blue: 0.12, alpha: 1), shiny: 0.4)]
                band.position = v3(0, 2.2, l * 0.06)
                root.addChildNode(band)
                box(0.34, 0.12, 0.14, 0.04, mat(SKColor(white: 0.05, alpha: 1), shiny: 0.9), y: 2.1, z: l * 0.06 - 0.26)
                // Rotulación: costados de la moto y espalda del agente
                let msw = l * 0.62, msh: CGFloat = 0.5
                let msm = SCNMaterial()
                msm.lightingModel = .lambert
                msm.diffuse.contents = cached("motoside\(variant)") { TextureFactory.motoSideImage(variant: variant, aspect: msw / msh) }
                for sx in [-1.0, 1.0] as [CGFloat] {
                    let sp = SCNNode(geometry: SCNPlane(width: msw, height: msh))
                    sp.geometry?.materials = [msm]
                    sp.position = v3(sx * (w * 0.25 + 0.012), 0.85, -l * 0.02)
                    sp.eulerAngles = v3(0, sx > 0 ? .pi / 2 : -.pi / 2, 0)
                    root.addChildNode(sp)
                }
                let vm = SCNMaterial()
                vm.lightingModel = .lambert
                vm.diffuse.contents = cached("motovest") { TextureFactory.motoVestImage() }
                let vp = SCNNode(geometry: SCNPlane(width: w * 0.92, height: 0.74))
                vp.geometry?.materials = [vm]
                vp.position = v3(0, 1.5, l * 0.245)
                root.addChildNode(vp)
            }
            // Horquilla delantera
            box(w * 0.10, 0.7, 0.12, 0.03, wheelMat, y: 0.82, z: -l * 0.34)
            for z in [-l * 0.34, l * 0.34] as [CGFloat] {
                let cyl = SCNCylinder(radius: 0.42, height: 0.2)
                cyl.materials = [wheelMat]
                let wheel = SCNNode(geometry: cyl)
                wheel.eulerAngles = v3(0, 0, .pi / 2)
                wheel.position = v3(0, 0.42, z)
                root.addChildNode(wheel)
                let rimMat = SCNMaterial()
                rimMat.lightingModel = .lambert
                rimMat.diffuse.contents = cached("rimface") { TextureFactory.wheelImage() }
                for sx in [-1.0, 1.0] as [CGFloat] {
                    let face = SCNNode(geometry: SCNPlane(width: 0.78, height: 0.78))
                    face.geometry?.materials = [rimMat]
                    face.position = v3(sx * 0.105, 0.42, z)
                    face.eulerAngles = v3(0, sx > 0 ? .pi / 2 : -.pi / 2, 0)
                    root.addChildNode(face)
                }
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

        // Llantas de aleación y sombra de los pasos de rueda
        let rimFaceMat = SCNMaterial()
        rimFaceMat.lightingModel = .lambert
        rimFaceMat.diffuse.contents = cached("rimface") { TextureFactory.wheelImage() }
        let archMat = SCNMaterial()
        archMat.lightingModel = .constant
        archMat.diffuse.contents = cached("archshade") { TextureFactory.archImage() }
        let bodyHalf: CGFloat = kind == .car ? w * 0.5 : w * 0.48
        for z in wheelZs {
            for side in [-1.0, 1.0] as [CGFloat] {
                let cyl = SCNCylinder(radius: 0.38, height: 0.34)
                cyl.materials = [wheelMat]
                let wheel = SCNNode(geometry: cyl)
                wheel.eulerAngles = v3(0, 0, .pi / 2)
                wheel.position = v3(side * (w / 2 - 0.05), 0.38, z)
                root.addChildNode(wheel)
                let hubGeo = SCNCylinder(radius: 0.22, height: 0.30)
                hubGeo.materials = [hubMat]
                let hub = SCNNode(geometry: hubGeo)
                hub.eulerAngles = v3(0, 0, .pi / 2)
                hub.position = wheel.position
                root.addChildNode(hub)
                // Llanta: aro metálico en la cara exterior del neumático
                let rimGeo = SCNTorus(ringRadius: 0.29, pipeRadius: 0.045)
                rimGeo.materials = [hubMat]
                let rim = SCNNode(geometry: rimGeo)
                rim.eulerAngles = v3(0, 0, .pi / 2)
                rim.position = v3(wheel.position.x + side * 0.17, wheel.position.y, z)
                root.addChildNode(rim)
                let faceGeo = SCNPlane(width: 0.56, height: 0.56)
                faceGeo.materials = [rimFaceMat]
                let face = SCNNode(geometry: faceGeo)
                face.eulerAngles = v3(0, side > 0 ? .pi / 2 : -.pi / 2, 0)
                face.position = v3(wheel.position.x + side * 0.176, wheel.position.y, z)
                root.addChildNode(face)
                let archGeo = SCNPlane(width: 1.04, height: 1.04)
                archGeo.materials = [archMat]
                let arch = SCNNode(geometry: archGeo)
                arch.eulerAngles = v3(0, side > 0 ? .pi / 2 : -.pi / 2, 0)
                arch.position = v3(side * (bodyHalf + 0.008), 0.42, z)
                root.addChildNode(arch)
            }
        }

        // Faros y pilotos
        let head = mat(SKColor(white: 1, alpha: 1), shiny: 1, emission: SKColor(red: 1, green: 0.95, blue: 0.7, alpha: 1))
        let tail = mat(SKColor(red: 0.5, green: 0, blue: 0, alpha: 1), shiny: 0.5, emission: SKColor(red: 1, green: 0.1, blue: 0.1, alpha: 1))
        let lampY: CGFloat = kind == .car ? 0.70 : 0.78
        for side in [-1.0, 1.0] as [CGFloat] {
            box(w * 0.22, 0.16, 0.06, 0.02, head, y: lampY, z: -l / 2 - 0.01, x: side * w * 0.3)
            box(w * 0.22, 0.16, 0.06, 0.02, tail, y: lampY, z: l / 2 + 0.01, x: side * w * 0.3)
        }

        // Parachoques, parrilla, matrícula, piloto corrido y retrovisores
        if kind != .bike {
            let dark = mat(SKColor(white: 0.05, alpha: 1), shiny: 0.4)
            box(w * 0.98, 0.14, 0.14, 0.05, dark, y: 0.40, z: -l / 2 - 0.02)
            box(w * 0.98, 0.14, 0.14, 0.05, dark, y: 0.40, z: l / 2 + 0.02)
            box(w * 0.46, 0.14, 0.05, 0.02, dark, y: 0.66, z: -l / 2 - 0.02)
            if kind != .car && kind != .van {
                box(w * 0.26, 0.13, 0.03, 0.01, mat(SKColor.white, shiny: 0.3), y: 0.52, z: l / 2 + 0.07)
            }
            if kind == .car || kind == .van {
                box(w * 0.74, 0.05, 0.04, 0, tail, y: 0.92, z: l / 2 + 0.01)
                let mz: CGFloat = kind == .car ? -l * 0.20 : -l * 0.27
                for side in [-1.0, 1.0] as [CGFloat] {
                    box(0.14, 0.1, 0.2, 0.03, bodyDark, y: kind == .car ? carRoofY * 0.70 : 1.45, z: mz, x: side * (w / 2 + 0.08))
                }
            }
        }

        // Detalle realista de turismos y furgonetas: delantera, trasera con matrícula y costados
        if kind == .car || kind == .van {
            let plateSeed = Int(w * 977 + l * 31) % 97
            let dstyle = kind == .van ? 5 : carStyle
            let fm = SCNMaterial()
            fm.lightingModel = .lambert
            fm.diffuse.contents = cached("carfront\(dstyle)-\(plateSeed)") { TextureFactory.carFrontImage(style: dstyle, seed: plateSeed) }
            let rm2 = SCNMaterial()
            rm2.lightingModel = .lambert
            rm2.diffuse.contents = cached("carrear\(dstyle)-\(plateSeed)") { TextureFactory.carRearImage(style: dstyle, seed: plateSeed) }
            let fw = kind == .car ? w * 0.82 : w * 0.96
            let fy: CGFloat = kind == .car ? 0.63 : 0.65
            let frontPlane = SCNNode(geometry: SCNPlane(width: fw, height: 0.62))
            frontPlane.geometry?.materials = [fm]
            frontPlane.position = v3(0, fy, -l / 2 - 0.022)
            frontPlane.eulerAngles = v3(0, .pi, 0)
            root.addChildNode(frontPlane)
            let rearPlane = SCNNode(geometry: SCNPlane(width: fw, height: 0.62))
            rearPlane.geometry?.materials = [rm2]
            rearPlane.position = v3(0, fy, l / 2 + 0.022)
            root.addChildNode(rearPlane)
            let sw = kind == .car ? l * 0.70 : l * 0.9
            let sh2: CGFloat = kind == .car ? 0.64 : 1.7
            let sy: CGFloat = kind == .car ? 0.66 : 1.18
            let sm = SCNMaterial()
            sm.lightingModel = .lambert
            sm.diffuse.contents = cached("carside\(kind.rawValue)-\(Int(sw / sh2 * 10))") {
                TextureFactory.carSideImage(van: kind == .van, aspect: sw / sh2)
            }
            for side in [-1.0, 1.0] as [CGFloat] {
                let sp = SCNNode(geometry: SCNPlane(width: sw, height: sh2))
                sp.geometry?.materials = [sm]
                sp.position = v3(side * ((kind == .car ? w * 0.5 : w * 0.48) + 0.006), sy, 0)
                sp.eulerAngles = v3(0, side > 0 ? .pi / 2 : -.pi / 2, 0)
                root.addChildNode(sp)
            }
        }

        // Rotulación real de los servicios de emergencia
        if service >= 0 && kind != .bike {
            let pw: CGFloat, ph: CGFloat, cy: CGFloat, cz: CGFloat, sx: CGFloat
            switch kind {
            case .car: pw = l * 0.66; ph = 0.72; cy = 0.72; cz = l * 0.02; sx = w / 2 + 0.012
            case .bike: pw = 0.01; ph = 0.01; cy = 0; cz = 0; sx = 0
            case .van: pw = l * 0.58; ph = 1.55; cy = 1.32; cz = l * 0.19; sx = w * 0.48 + 0.012
            default: pw = l * 0.70; ph = 2.0; cy = 1.9; cz = l * 0.14; sx = w / 2 + 0.012
            }
            let img = cached("svc\(service)-\(variant)-\(Int(pw / ph * 10))") {
                TextureFactory.serviceDecalImage(service: service, aspect: pw / ph, variant: variant)
            }
            let dm = SCNMaterial()
            dm.lightingModel = .lambert
            dm.diffuse.contents = img
            for side in [-1.0, 1.0] as [CGFloat] {
                let plane = SCNPlane(width: pw, height: ph)
                plane.materials = [dm]
                let n = SCNNode(geometry: plane)
                n.position = v3(side * sx, cy, cz)
                n.eulerAngles = v3(0, side > 0 ? .pi / 2 : -.pi / 2, 0)
                root.addChildNode(n)
            }
            // Trasera: es la cara que más se ve desde la cámara
            let rw: CGFloat, rh: CGFloat, ry: CGFloat, rz: CGFloat
            switch kind {
            case .car: rw = w * 0.84; rh = 0.40; ry = 0.80; rz = l / 2 + 0.015
            case .bike: rw = 0.01; rh = 0.01; ry = 0; rz = 0
            case .van: rw = w * 0.90; rh = 1.45; ry = 1.30; rz = l / 2 + 0.015
            default: rw = w * 0.92; rh = 1.80; ry = 1.90; rz = l * 0.5 + 0.015
            }
            let rimg = cached("svcr\(service)-\(variant)-\(kind.rawValue)") {
                TextureFactory.serviceRearImage(service: service, aspect: rw / rh, variant: variant)
            }
            let rm = SCNMaterial()
            rm.lightingModel = .lambert
            rm.diffuse.contents = rimg
            let rplane = SCNPlane(width: rw, height: rh)
            rplane.materials = [rm]
            let rnode = SCNNode(geometry: rplane)
            rnode.position = v3(0, ry, rz)
            root.addChildNode(rnode)
        }

        // Taxi: cartel luminoso sobre el techo
        if taxi {
            let lit = SKColor(red: 1, green: 0.95, blue: 0.7, alpha: 1)
            box(w * 0.34, 0.2, 0.3, 0.05, mat(lit, shiny: 0.4, emission: SKColor(red: 0.6, green: 0.55, blue: 0.3, alpha: 1)),
                y: kind == .car ? carRoofY + 0.12 : 1.64, z: 0)
        }

        // Luces de emergencia (ambulancia)
        if emergency {
            // Barra de luces pegada al techo: dos celdas rojas y dos azules que destellan por turnos (doble destello).
            // Posición de la barra según el vehículo: techo del coche, de la furgoneta o de la cabina.
            let roofY: CGFloat = kind == .car ? carRoofY + 0.03 : (kind == .truck ? 2.22 : (kind == .bike ? 2.5 : 2.33))
            let barZ: CGFloat = kind == .car ? (carShapes[carStyle].rails ? l * 0.10 : 0) : (kind == .truck ? -l * 0.38 : (kind == .bike ? l * 0.1 : l * 0.05))
            let base = SCNNode(geometry: SCNBox(width: w * 0.74, height: 0.1, length: 0.36, chamferRadius: 0.03))
            base.geometry?.materials = [mat(SKColor(white: 0.08, alpha: 1), shiny: 0.5)]
            base.position = v3(0, roofY + 0.05, barZ)
            root.addChildNode(base)
            // En Cataluña los tres servicios (Mossos, SEM y Bombers) llevan luces azules.
            let colors = [SKColor(red: 0.1, green: 0.35, blue: 1, alpha: 1), SKColor(red: 0.25, green: 0.55, blue: 1, alpha: 1)]
            for (i, col) in colors.enumerated() {
                let sign: CGFloat = i == 0 ? -1 : 1
                let dim = SKColor(red: 0.03, green: 0.06, blue: 0.3, alpha: 1)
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

    /// Silueta lateral extruida a lo ancho: en el perfil, x positiva = delante del vehículo, y = altura.
    /// Las esquinas del polígono se redondean con curvas, así la carrocería no parece una caja.
    private func profileNode(_ key: String, _ pts: [CGPoint], width: CGFloat, chamfer: CGFloat, _ m: SCNMaterial) -> SCNNode {
        let geo: SCNGeometry
        if let cachedGeo = profileCache[key], let copy = cachedGeo.copy() as? SCNGeometry {
            geo = copy
        } else {
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            let path = CGMutablePath()
            let n = pts.count
            path.move(to: mid(pts[n - 1], pts[0]))
            for i in 0..<n {
                path.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i])
            }
            path.closeSubpath()
            #if canImport(UIKit)
            let bp = UIBezierPath(cgPath: path)
            #else
            let bp = NSBezierPath(cgPath: path)
            #endif
            let shape = SCNShape(path: bp, extrusionDepth: width)
            shape.chamferRadius = chamfer
            profileCache[key] = shape
            geo = (shape.copy() as? SCNGeometry) ?? shape
        }
        geo.materials = [m]
        let node = SCNNode(geometry: geo)
        // Centra la extrusión y gira el perfil: +x del perfil pasa a ser hacia delante (-Z)
        let (mn, mx) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation(0, 0, (mn.z + mx.z) / 2)
        node.eulerAngles = v3(0, .pi / 2, 0)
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
            // Cono de obras suelto, con banda reflectante
            let orange = mat(SKColor(red: 1.0, green: 0.4, blue: 0.08, alpha: 1), shiny: 0.5)
            let white = mat(SKColor(white: 0.95, alpha: 1), shiny: 0.4)
            let base = mat(SKColor(white: 0.1, alpha: 1), shiny: 0.2)
            let b = SCNNode(geometry: SCNBox(width: 0.7, height: 0.06, length: 0.7, chamferRadius: 0.03))
            b.geometry?.materials = [base]
            b.position = v3(0, 0.03, 0)
            root.addChildNode(b)
            let cone = SCNNode(geometry: SCNCone(topRadius: 0.06, bottomRadius: 0.27, height: 1.0))
            cone.geometry?.materials = [orange]
            cone.position = v3(0, 0.56, 0)
            root.addChildNode(cone)
            let band = SCNNode(geometry: SCNCone(topRadius: 0.12, bottomRadius: 0.17, height: 0.22))
            band.geometry?.materials = [white]
            band.position = v3(0, 0.68, 0)
            root.addChildNode(band)
        case 10, 11:
            // Panel direccional de chevrones sobre un poste
            let postMat = mat(SKColor(white: 0.25, alpha: 1), shiny: 0.3)
            for px in [-0.7, 0.7] as [CGFloat] {
                let post = SCNNode(geometry: SCNCylinder(radius: 0.05, height: 1.3))
                post.geometry?.materials = [postMat]
                post.position = v3(px, 0.65, 0)
                root.addChildNode(post)
            }
            let board = SCNPlane(width: 2.1, height: 0.7)
            let isRight = kind == 10
            board.materials = [flatMaterial(image: cached(isRight ? "chevR" : "chevL") {
                TextureFactory.chevronImage(right: isRight)
            })]
            let boardNode = SCNNode(geometry: board)
            boardNode.position = v3(0, 1.35, 0)
            root.addChildNode(boardNode)
            // Balizas ámbar intermitentes sobre el panel
            let amber = SKColor(red: 1, green: 0.62, blue: 0.05, alpha: 1)
            for lx in [-0.8, 0.8] as [CGFloat] {
                let lamp = SCNNode(geometry: SCNSphere(radius: 0.13))
                lamp.geometry?.materials = [mat(amber, shiny: 0.2, emission: amber)]
                lamp.position = v3(lx, 1.85, 0)
                lamp.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.15, duration: 0.35), .fadeOpacity(to: 1, duration: 0.35)])))
                root.addChildNode(lamp)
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
        case 13, 14, 15, 16, 17, 18:
            // Señal de obras en el margen: poste y panel (triángulo de obras o panel azul de carril)
            let tri = kind == 13
            let bw: CGFloat = tri ? 1.7 : 1.5
            let bh: CGFloat = tri ? 1.5 : 2.1
            let post = SCNNode(geometry: SCNCylinder(radius: 0.06, height: 3.6))
            post.geometry?.materials = [mat(SKColor(white: 0.45, alpha: 1), shiny: 0.5)]
            post.position = v3(0, 1.8, 0)
            root.addChildNode(post)
            let board = SCNPlane(width: bw, height: bh)
            let bm = flatMaterial(image: cached("roadsign\(kind)") { TextureFactory.roadSignImage(kind: kind) })
            bm.writesToDepthBuffer = true
            board.materials = [bm]
            let boardNode = SCNNode(geometry: board)
            boardNode.position = v3(0, 3.6 - bh / 2 - 0.1, 0.08)
            root.addChildNode(boardNode)
        case 12:
            // Línea amarilla provisional de obras
            let line = SCNPlane(width: w, height: l)
            line.materials = [flatMaterial(image: cached("workline") { TextureFactory.workLineImage() })]
            let lineNode = SCNNode(geometry: line)
            lineNode.eulerAngles = v3(-.pi / 2, 0, 0)
            lineNode.position = v3(0, 0.06, 0)
            root.addChildNode(lineNode)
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

    /// Carrocería de turismo de cada coche del jugador.
    private func playerStyle(_ id: String) -> Int {
        switch id {
        case "urbano", "cometa": return 1
        case "deportivo", "relampago": return 4
        case "saltarin", "blindado": return 2
        default: return 0
        }
    }

    private func buildPlayer(_ game: GameScene) {
        playerNode?.removeFromParentNode()
        damageSmoke = nil
        dentCount = 0
        let car = game.car
        let w = laneUnits * 0.6
        let l = w * car.kind.length
        playerDims = CGSize(width: w, height: l)
        let node = buildVehicle(kind: car.kind, w: w, l: l, body: car.body, accent: car.accent, style: playerStyle(car.id))
        node.childNode(withName: "blob", recursively: false)?.removeFromParentNode()
        headlightZ = -l / 2
        buildPlayerFx(node, w: w, l: l)
        if !game.plate.isEmpty { node.addChildNode(plateNode(game.plate, w: w, l: l)) }

        ghostNode?.removeFromParentNode()
        ghostNode = nil
        if !game.ghostTrack.isEmpty {
            let ghost = buildVehicle(kind: car.kind, w: w, l: l, body: car.body, accent: car.accent, style: playerStyle(car.id))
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
        for t in shoulderLines {
            t.rs.isHidden = s.shoulderR
            t.rd.isHidden = !s.shoulderR
            t.ls.isHidden = s.shoulderL
            t.ld.isHidden = !s.shoulderL
        }
        syncDamage(s)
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

    /// Abolladuras y arañazos que se acumulan en la carrocería con cada vida perdida.
    private func buildDents(on node: SCNNode, count: Int) {
        node.childNode(withName: "dents", recursively: false)?.removeFromParentNode()
        guard count > 0 else { return }
        let w = playerDims.width, l = playerDims.height
        let holder = SCNNode()
        holder.name = "dents"
        func decal(_ seed: Int, size: CGFloat, pos: SCNVector3, euler: SCNVector3) {
            let m = SCNMaterial()
            m.lightingModel = .lambert
            m.diffuse.contents = cached("dent\(seed)") { TextureFactory.dentImage(seed: seed) }
            m.writesToDepthBuffer = false
            let n = SCNNode(geometry: SCNPlane(width: size, height: size))
            n.geometry?.materials = [m]
            n.position = pos
            n.eulerAngles = euler
            holder.addChildNode(n)
        }
        let specs: [(Int, CGFloat, SCNVector3, SCNVector3)] = [
            (1, 0.95, v3(-(w / 2 + 0.02), 0.72, -l * 0.24), v3(0, -.pi / 2, 0)),
            (2, 0.85, v3(w * 0.10, 1.04, -l * 0.27), v3(-.pi / 2, 0, 0)),
            (3, 0.95, v3(w / 2 + 0.02, 0.76, l * 0.20), v3(0, .pi / 2, 0)),
            (4, 0.9, v3(-w * 0.12, 0.72, l / 2 + 0.03), v3(0, 0, 0)),
            (5, 0.8, v3(w / 2 + 0.02, 0.70, -l * 0.30), v3(0, .pi / 2, 0))
        ]
        for i in 0..<min(count, specs.count) {
            let sp = specs[i]
            decal(sp.0, size: sp.1, pos: sp.2, euler: sp.3)
        }
        if count >= 2 {
            // Paragolpes delantero hundido y torcido
            let bump = SCNNode(geometry: SCNBox(width: w * 0.9, height: 0.16, length: 0.2, chamferRadius: 0.04))
            bump.geometry?.materials = [mat(SKColor(white: 0.10, alpha: 1), shiny: 0.3)]
            bump.position = v3(0.05, 0.50, -l / 2 - 0.02)
            bump.eulerAngles = v3(0.2, 0, 0.08)
            holder.addChildNode(bump)
        }
        node.addChildNode(holder)
    }

    /// Humo del capó cuando el coche está tocado y chispas al recibir un golpe.
    private func syncDamage(_ s: Snapshot3D) {
        guard let node = playerNode else { return }
        if damageSmoke == nil {
            let smoke = SCNParticleSystem()
            smoke.birthRate = 0
            smoke.particleLifeSpan = 1.4
            smoke.particleVelocity = 2.2
            smoke.emittingDirection = v3(0, 1, 0.5)
            smoke.spreadingAngle = 20
            smoke.particleImage = TextureFactory.glowImage()
            smoke.particleSize = 0.7
            smoke.particleSizeVariation = 0.3
            smoke.particleColor = SKColor(white: 0.25, alpha: 0.6)
            smoke.blendMode = .alpha
            let sn = SCNNode()
            sn.name = "damageSmoke"
            sn.position = v3(0, 1.1, -1.6)
            sn.addParticleSystem(smoke)
            node.addChildNode(sn)
            damageSmoke = smoke
        }
        let lostCount = max(0, s.maxLives - s.lives)
        if lostCount != dentCount {
            dentCount = lostCount
            buildDents(on: node, count: lostCount)
        }
        let lost = CGFloat(lostCount)
        let frac = s.maxLives > 1 ? lost / CGFloat(s.maxLives - 1) : 0
        damageSmoke?.birthRate = frac > 0 ? 6 + 22 * min(1, frac) : 0
        if s.hurtCount != lastHurtCount {
            lastHurtCount = s.hurtCount
            let spark = SCNParticleSystem()
            spark.birthRate = 700
            spark.emissionDuration = 0.12
            spark.loops = false
            spark.particleLifeSpan = 0.5
            spark.particleVelocity = 7
            spark.particleVelocityVariation = 3
            spark.emittingDirection = v3(0, 1, 0)
            spark.spreadingAngle = 80
            spark.acceleration = v3(0, -9, 0)
            spark.particleImage = TextureFactory.glowImage()
            spark.particleSize = 0.16
            spark.particleColor = SKColor(red: 1, green: 0.7, blue: 0.2, alpha: 1)
            spark.blendMode = .additive
            let sn = SCNNode()
            sn.position = v3(0, 0.9, -0.8)
            sn.addParticleSystem(spark)
            node.addChildNode(sn)
            sn.runAction(.sequence([.wait(duration: 1.2), .removeFromParentNode()]))
        }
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

    /// Personal a pie junto al vehículo de emergencia aparcado, según el servicio:
    /// bomberos con la manguera, sanitarios con una camilla o agentes con un detenido.
    private func buildCrew(service: Int, dir: CGFloat, w: CGFloat, l: CGFloat) -> SCNNode {
        let crew = SCNNode()
        crew.name = "crew"
        let navy = mat(SKColor(red: 0.08, green: 0.10, blue: 0.20, alpha: 1), shiny: 0.2)
        let yellow = mat(SKColor(red: 0.98, green: 0.82, blue: 0.1, alpha: 1), shiny: 0.5)
        let lime = mat(SKColor(red: 0.80, green: 0.90, blue: 0.15, alpha: 1), shiny: 0.4)
        let white = mat(SKColor(white: 0.95, alpha: 1), shiny: 0.4)
        let orange = mat(SKColor(red: 0.90, green: 0.45, blue: 0.10, alpha: 1), shiny: 0.2)
        let grey = mat(SKColor(white: 0.40, alpha: 1), shiny: 0.2)
        let redHelmet = mat(SKColor(red: 0.85, green: 0.12, blue: 0.10, alpha: 1), shiny: 0.7)
        let skin = mat(SKColor(red: 0.85, green: 0.65, blue: 0.52, alpha: 1), shiny: 0.2)
        let hair = mat(SKColor(white: 0.10, alpha: 1), shiny: 0.2)
        func person(at p: SCNVector3, top: SCNMaterial, stripe: SCNMaterial?, legs: SCNMaterial, head: SCNMaterial,
                    armsUp: Bool = false) -> SCNNode {
            let n = SCNNode()
            func part(_ g: SCNGeometry, _ m: SCNMaterial, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat = 0) -> SCNNode {
                g.materials = [m]
                let pn = SCNNode(geometry: g)
                pn.position = v3(x, y, z)
                n.addChildNode(pn)
                return pn
            }
            _ = part(SCNBox(width: 0.32, height: 0.72, length: 0.22, chamferRadius: 0.04), legs, 0, 0.36)
            _ = part(SCNBox(width: 0.44, height: 0.62, length: 0.28, chamferRadius: 0.05), top, 0, 1.02)
            if let stripe {
                _ = part(SCNBox(width: 0.45, height: 0.08, length: 0.29, chamferRadius: 0.01), stripe, 0, 0.86)
            }
            _ = part(SCNSphere(radius: 0.14), skin, 0, 1.46)
            _ = part(SCNSphere(radius: 0.19), head, 0, 1.54)
            for sx in [-1.0, 1.0] as [CGFloat] {
                let arm = part(SCNBox(width: 0.1, height: 0.55, length: 0.1, chamferRadius: 0.03), top, sx * 0.28, armsUp ? 1.45 : 0.98)
                if armsUp { arm.eulerAngles = v3(0, 0, -sx * 0.25) }
            }
            n.position = p
            return n
        }
        let x1 = dir * (w * 0.5 + 1.2)
        switch service {
        case 0:
            // Dos sanitarios con una camilla hacia la puerta del hospital
            crew.addChildNode(person(at: v3(dir * (w * 0.5 + 2.8), 0, -l * 0.18), top: lime, stripe: grey, legs: navy, head: hair))
            crew.addChildNode(person(at: v3(dir * (w * 0.5 + 2.8), 0, l * 0.22), top: lime, stripe: grey, legs: navy, head: hair))
            let bed = SCNNode(geometry: SCNBox(width: 0.8, height: 0.12, length: 1.9, chamferRadius: 0.04))
            bed.geometry?.materials = [white]
            bed.position = v3(dir * (w * 0.5 + 2.8), 0.82, l * 0.02)
            crew.addChildNode(bed)
            let blanket = SCNNode(geometry: SCNBox(width: 0.7, height: 0.14, length: 1.1, chamferRadius: 0.05))
            blanket.geometry?.materials = [mat(SKColor(red: 0.2, green: 0.45, blue: 0.85, alpha: 1), shiny: 0.2)]
            blanket.position = v3(dir * (w * 0.5 + 2.8), 0.95, l * 0.06)
            crew.addChildNode(blanket)
            for lz in [-0.7, 0.7] as [CGFloat] {
                let leg = SCNNode(geometry: SCNBox(width: 0.7, height: 0.8, length: 0.06, chamferRadius: 0))
                leg.geometry?.materials = [grey]
                leg.position = v3(dir * (w * 0.5 + 2.8), 0.4, l * 0.02 + lz)
                crew.addChildNode(leg)
            }
        case 1:
            // Dos agentes con un detenido con las manos arriba
            crew.addChildNode(person(at: v3(x1, 0, -l * 0.25), top: navy, stripe: white, legs: navy, head: navy))
            crew.addChildNode(person(at: v3(x1 + dir * 1.8, 0, l * 0.10), top: navy, stripe: white, legs: navy, head: navy))
            crew.addChildNode(person(at: v3(x1 + dir * 0.9, 0, l * 0.0), top: orange, stripe: nil, legs: grey, head: hair, armsUp: true))
        default:
            crew.addChildNode(person(at: v3(dir * (w * 0.5 + 2.4), 0, l * 0.04), top: navy, stripe: yellow, legs: navy, head: redHelmet))
            crew.addChildNode(person(at: v3(dir * (w * 0.5 + 1.0), 0, -l * 0.28), top: navy, stripe: yellow, legs: navy, head: redHelmet))
            crew.addChildNode(person(at: v3(dir * (w * 0.5 + 1.2), 0, l * 0.30), top: navy, stripe: yellow, legs: navy, head: redHelmet))
            // Manguera tendida desde el camión hasta el bombero
            let hoseGeo = SCNBox(width: 2.4, height: 0.12, length: 0.12, chamferRadius: 0.05)
            hoseGeo.materials = [mat(SKColor(red: 0.95, green: 0.78, blue: 0.12, alpha: 1), shiny: 0.3)]
            let hose = SCNNode(geometry: hoseGeo)
            hose.position = v3(dir * (w * 0.5 + 1.2), 0.08, l * 0.04)
            crew.addChildNode(hose)
        }
        return crew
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
                                    emergency: c.emergency, taxi: c.taxi, service: c.service, variant: c.variant, style: c.style)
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
            // Chorro de agua de los bomberos hacia el edificio en llamas
            let dir: CGFloat = s.landmarkSide < 0 ? -1 : 1
            let cw = c.w * k, cl = c.l * k
            if c.crew && node.childNode(withName: "crew", recursively: false) == nil {
                node.addChildNode(buildCrew(service: c.service, dir: dir, w: cw, l: cl))
            }
            let sprayNode = node.childNode(withName: "spray", recursively: false)
            if c.spray && sprayNode == nil {
                let container = SCNNode()
                container.name = "spray"
                let water = SCNParticleSystem()
                water.birthRate = 320
                water.particleLifeSpan = 0.75
                water.particleLifeSpanVariation = 0.1
                water.particleVelocity = 7.5
                water.particleVelocityVariation = 0.8
                water.emittingDirection = v3(dir * 0.8, 0.9, 0)
                water.spreadingAngle = 4
                water.acceleration = v3(0, -9, 0)
                water.particleImage = TextureFactory.glowImage()
                water.particleSize = 0.34
                water.particleSizeVariation = 0.1
                water.particleColor = SKColor(red: 0.72, green: 0.88, blue: 1, alpha: 0.9)
                water.blendMode = .additive
                let spout = SCNNode()
                spout.position = v3(dir * 0.5, 3.1, -cl * 0.1)
                spout.addParticleSystem(water)
                container.addChildNode(spout)
                // Segunda manguera, la que sujetan los bomberos a pie
                if let hose = water.copy() as? SCNParticleSystem {
                    hose.birthRate = 220
                    hose.particleVelocity = 8.5
                    hose.emittingDirection = v3(dir * 1.0, 0.3, 0)
                    hose.acceleration = v3(0, -7, 0)
                    hose.particleLifeSpan = 0.6
                    let hoseNode = SCNNode()
                    hoseNode.position = v3(dir * (cw * 0.5 + 2.4), 1.15, cl * 0.04)
                    hoseNode.addParticleSystem(hose)
                    container.addChildNode(hoseNode)
                }
                node.addChildNode(container)
            } else if !c.spray, let sprayNode {
                sprayNode.removeFromParentNode()
            }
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
    private var fireSystem: SCNParticleSystem?
    private var fireNodeRef: SCNNode?
    private var smokeSystem: SCNParticleSystem?
    private var fireWall: SCNMaterial?
    private var fireGlowMat: SCNMaterial?
    private var burntKey = -1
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
                let glowMat = mat(glow, shiny: 0.2, emission: glow)
                fireWall = wall
                fireGlowMat = glowMat
                burntKey = -1
                block(9, 5, 9, wall, y: 2.5)
                block(9.6, 0.8, 9.6, roof, y: 5.4)
                for zz in [-2.5, 2.5] as [CGFloat] {
                    block(0.2, 1.4, 1.6, glowMat, x: toRoad, y: 2.8, z: zz)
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
                fireSystem = fire
                fireNodeRef = fireNode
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
                smokeSystem = smoke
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
        if s.landmark == 1, let fire = fireSystem {
            // El fuego baja de intensidad mientras los bomberos echan agua.
            fire.birthRate = 55 * s.landmarkFire
            fireNodeRef?.isHidden = s.landmarkFire <= 0.02
            // La casa se va ennegreciendo, las ventanas se apagan y el humo pasa a vapor claro.
            let key = Int((1 - s.landmarkFire) * 20)
            if key != burntKey {
                burntKey = key
                let burnt = CGFloat(key) / 20
                fireWall?.diffuse.contents = SKColor(red: 0.30 - 0.23 * burnt, green: 0.22 - 0.17 * burnt, blue: 0.18 - 0.14 * burnt, alpha: 1)
                let live = 1 - burnt
                fireGlowMat?.emission.contents = SKColor(red: live, green: 0.45 * live, blue: 0.08 * live, alpha: 1)
                fireGlowMat?.diffuse.contents = SKColor(red: 0.2 + 0.8 * live, green: 0.1 + 0.35 * live, blue: 0.05 + 0.03 * live, alpha: 1)
                let g = 0.18 + 0.5 * burnt
                smokeSystem?.particleColor = SKColor(white: g, alpha: 0.55)
            }
        }
        landmarkNode?.position = v3(side > 0 ? 15 : -18, 0, wz(s.landmarkY))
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
