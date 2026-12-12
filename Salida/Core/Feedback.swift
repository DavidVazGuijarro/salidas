import Foundation
import AVFoundation
import GameController

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Vibración

enum Haptics {
    static func impact(heavy: Bool) {
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: heavy ? .heavy : .light)
        generator.impactOccurred()
        #elseif canImport(AppKit)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
        #endif
    }

    static func selection() {
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #elseif canImport(AppKit)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        #endif
    }
}

// MARK: - Mando

/// Cruceta y stick izquierdo de cualquier mando compatible con GameController.
final class GamepadInput {
    static let shared = GamepadInput()

    var onMove: ((Int) -> Void)?
    var onJump: (() -> Void)?
    var onDuck: (() -> Void)?
    private var observer: NSObjectProtocol?

    func start() {
        for controller in GCController.controllers() {
            bind(controller)
        }
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] note in
            if let controller = note.object as? GCController {
                self?.bind(controller)
            }
        }
    }

    func stop() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        observer = nil
        onMove = nil
        onJump = nil
        onDuck = nil
    }

    private func bind(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        pad.dpad.left.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onMove?(-1) }
        }
        pad.dpad.right.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onMove?(1) }
        }
        pad.leftThumbstick.left.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onMove?(-1) }
        }
        pad.leftThumbstick.right.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onMove?(1) }
        }
        pad.buttonA.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onJump?() }
        }
        pad.dpad.up.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onJump?() }
        }
        pad.buttonB.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onDuck?() }
        }
        pad.dpad.down.pressedChangedHandler = { [weak self] _, _, pressed in
            if pressed { self?.onDuck?() }
        }
    }
}

// MARK: - Sonido

enum SoundEffect: Hashable {
    case nearMiss, crash, coin, exit, thud, horn, hornDouble, hornTruck, water
}

/// Motor sintético (bucle de ondas graves cuyo tono sube con la velocidad)
/// más unos efectos cortos generados por código. No usa ningún archivo de audio.
final class EngineSound {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sfx = AVAudioPlayerNode()
    private let varispeed = AVAudioUnitVarispeed()
    private let musicBase = AVAudioPlayerNode()
    private let musicLead = AVAudioPlayerNode()
    private var musicBuffers: (AVAudioPCMBuffer, AVAudioPCMBuffer)?
    private var effects: [SoundEffect: AVAudioPCMBuffer] = [:]
    private let wind = AVAudioPlayerNode()
    private var gear = 0
    private var currentRate: Float = 0.7
    private var shiftDip: Float = 0
    private let siren = AVAudioPlayerNode()
    private let sirenSpeed = AVAudioUnitVarispeed()
    private var sirenBuffers: [AVAudioPCMBuffer] = []
    private var sirenOn = false
    private let traffic = AVAudioPlayerNode()
    private let trafficSpeed = AVAudioUnitVarispeed()
    private var trafficBuffers: [AVAudioPCMBuffer] = []
    private var trafficKind = -1
    private var trafficVol: Float = 0
    /// 0 gasolina, 1 eléctrico, 2 diésel, 3 deportivo, 4 pesado.
    private let profile: Int
    private var ready = false
    private var muted = false

    private static func makeBuffer(format: AVAudioFormat, seconds: Double, _ sample: (Double) -> Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        guard
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
            let channel = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let v = sample(Double(i) / format.sampleRate)
            channel[i] = Float(max(-1, min(1, v)))
        }
        return buffer
    }

    init(profile: Int = 0) {
        self.profile = profile
        let sampleRate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        // Motor: 1 s = 60 ciclos exactos de 60 Hz, para que el bucle no haga clic.
        var noise = SplitMix64(seed: 7)
        guard let loop = Self.makeBuffer(format: format, seconds: 1.0, { t in
            var s = 0.0
            // Motor de combustión: una explosión por pulso, con un golpe grave que se apaga rápido
            // y un tono metálico. Cada pulso varía un poco para que no suene a máquina de coser.
            func frac(_ x: Double) -> Double { x - x.rounded(.down) }
            func pulseEngine(rate fp: Double, decay: Double, tone: Double, rasp: Double, thump: Double) -> Double {
                let idx = Int(t * fp)
                let tl = frac(t * fp) / fp
                let jitter = 0.78 + 0.22 * frac(abs(sin(Double(idx) * 12.9898)) * 43758.5453)
                let alt = idx % 2 == 0 ? 1.0 : 0.82
                var v = exp(-tl * decay) * sin(2 * .pi * tone * tl)
                v += 0.6 * exp(-tl * decay * 0.45) * sin(2 * .pi * tone * 0.5 * tl)
                v += thump * exp(-tl * decay * 0.25) * sin(2 * .pi * (fp * 0.5) * tl)
                v += rasp * Double.random(in: -1...1, using: &noise) * exp(-tl * decay * 1.8)
                return v * jitter * alt
            }
            switch profile {
            case 1:
                // Eléctrico: zumbido limpio y agudo, casi sin ruido.
                s = 0.34 * sin(2 * .pi * 240 * t) + 0.22 * sin(2 * .pi * 480 * t)
                s += 0.10 * sin(2 * .pi * 960 * t) + 0.08 * sin(2 * .pi * 120 * t)
            case 2:
                // Diésel: pocos pulsos, golpe seco y grave.
                s = pulseEngine(rate: 30, decay: 150, tone: 130, rasp: 0.5, thump: 0.5) * 0.9
            case 3:
                // Deportivo: más pulsos, más agudo y con raspado.
                s = pulseEngine(rate: 100, decay: 380, tone: 320, rasp: 0.35, thump: 0.25) * 0.8
            case 4:
                // Pesado: muy grave y lento.
                s = pulseEngine(rate: 24, decay: 110, tone: 80, rasp: 0.4, thump: 0.7)
            default:
                s = pulseEngine(rate: 60, decay: 300, tone: 210, rasp: 0.25, thump: 0.35)
            }
            return s * 0.5
        }) else { return }

        // Viento y rodadura: ruido filtrado que sube con la velocidad.
        var windNoise = SplitMix64(seed: 23)
        var windLow = 0.0
        let windLoop = Self.makeBuffer(format: format, seconds: 1.0) { _ in
            let n = Double.random(in: -1...1, using: &windNoise)
            windLow += 0.12 * (n - windLow)
            return windLow * 2.2
        }

        // Bocina: dos tonos a la vez, corta o doble pitido.
        effects[.horn] = Self.makeBuffer(format: format, seconds: 0.5) { t in
            let env = min(1, t / 0.01) * min(1, (0.5 - t) / 0.03)
            return 0.22 * (sin(2 * .pi * 420 * t) + sin(2 * .pi * 530 * t)) * env
        }
        effects[.hornDouble] = Self.makeBuffer(format: format, seconds: 0.55) { t in
            let local = t < 0.25 ? t : t - 0.3
            guard local >= 0, local < 0.25 else { return 0 }
            let env = min(1, local / 0.008) * min(1, (0.25 - local) / 0.02)
            return 0.22 * (sin(2 * .pi * 470 * t) + sin(2 * .pi * 590 * t)) * env
        }

        // Bocina grave de camión y chorro de agua de los bomberos.
        effects[.hornTruck] = Self.makeBuffer(format: format, seconds: 0.8) { t in
            let env = min(1, t / 0.02) * min(1, (0.8 - t) / 0.06)
            return 0.26 * (sin(2 * .pi * 165 * t) + 0.8 * sin(2 * .pi * 208 * t) + 0.3 * sin(2 * .pi * 330 * t)) * env
        }
        var waterNoise = SplitMix64(seed: 23)
        var waterLow = 0.0
        effects[.water] = Self.makeBuffer(format: format, seconds: 0.9) { t in
            let n = Double.random(in: -1...1, using: &waterNoise)
            waterLow += 0.4 * (n - waterLow)
            let env = min(1, t / 0.08) * min(1, (0.9 - t) / 0.25)
            return (n - waterLow * 0.5) * 0.24 * env
        }

        // Motores del tráfico (bucles de 1 s): turismo, camión diésel y moto.
        func engineLoop(_ parts: [(Double, Double)], pulse: Double, depth: Double) -> AVAudioPCMBuffer? {
            Self.makeBuffer(format: format, seconds: 1.0) { t in
                var v = 0.0
                for (f, a) in parts { v += a * sin(2 * .pi * f * t) }
                let m = 1 - depth + depth * (0.5 + 0.5 * sin(2 * .pi * pulse * t))
                return 0.30 * v * m
            }
        }
        if let car = engineLoop([(90, 1.0), (180, 0.55), (270, 0.25)], pulse: 6, depth: 0.25),
           let truck = engineLoop([(55, 1.0), (110, 0.7), (165, 0.35), (220, 0.15)], pulse: 11, depth: 0.55),
           let bike = engineLoop([(150, 0.9), (300, 0.7), (450, 0.35), (600, 0.15)], pulse: 14, depth: 0.35) {
            trafficBuffers = [car, truck, bike]
        }

        // Sirenas (bucles): ambulancia (dos tonos), policía (barrido lento), bomberos (barrido rápido).
        func sirenBuffer(seconds: Double, _ freq: @escaping (Double) -> Double) -> AVAudioPCMBuffer? {
            var phase = 0.0
            return Self.makeBuffer(format: format, seconds: seconds) { t in
                phase += 2 * .pi * freq(t) / sampleRate
                let edge = min(1, t / 0.004) * min(1, (seconds - t) / 0.004)
                return 0.28 * (sin(phase) + 0.35 * sin(2 * phase) + 0.15 * sin(3 * phase)) * edge
            }
        }
        let amb = sirenBuffer(seconds: 2.0) { t in
            let hi = Int(t / 0.5) % 2 == 0
            return hi ? 960 : 770
        }
        let pol = sirenBuffer(seconds: 3.0) { t in 900 + 380 * sin(2 * .pi * t / 3.0 - .pi / 2) }
        let fire = sirenBuffer(seconds: 2.0) { t in 760 + 520 * (t.truncatingRemainder(dividingBy: 0.4) / 0.4) }
        if let amb, let pol, let fire { sirenBuffers = [amb, pol, fire] }

        // Moneda: dos notas agudas.
        effects[.coin] = Self.makeBuffer(format: format, seconds: 0.24) { t in
            let f = t < 0.07 ? 988.0 : 1319.0
            return 0.35 * sin(2 * .pi * f * t) * exp(-t * 10)
        }

        // Esquive: soplido de aire que sube de tono.
        var whooshNoise = SplitMix64(seed: 11)
        var lowpass = 0.0
        effects[.nearMiss] = Self.makeBuffer(format: format, seconds: 0.3) { t in
            let n = Double.random(in: -1...1, using: &whooshNoise)
            let a = 0.12 + 0.55 * (t / 0.3)
            lowpass += a * (n - lowpass)
            return lowpass * sin(.pi * t / 0.3) * 0.9
        }

        // Choque: golpe grave más ruido que se apaga.
        var crashNoise = SplitMix64(seed: 13)
        effects[.crash] = Self.makeBuffer(format: format, seconds: 0.55) { t in
            let n = Double.random(in: -1...1, using: &crashNoise)
            let thump = sin(2 * .pi * 70 * t) * exp(-t * 8) * 0.7
            return n * exp(-t * 7) * 0.6 + thump
        }

        // Bache o grieta: golpe seco y corto.
        var thudNoise = SplitMix64(seed: 17)
        effects[.thud] = Self.makeBuffer(format: format, seconds: 0.22) { t in
            let n = Double.random(in: -1...1, using: &thudNoise)
            return sin(2 * .pi * 55 * t) * exp(-t * 16) * 0.8 + n * exp(-t * 30) * 0.25
        }

        // Salida tomada: tres notas ascendentes.
        effects[.exit] = Self.makeBuffer(format: format, seconds: 0.55) { t in
            let f: Double
            let local: Double
            if t < 0.12 {
                f = 523.25
                local = t
            } else if t < 0.24 {
                f = 659.25
                local = t - 0.12
            } else {
                f = 783.99
                local = t - 0.24
            }
            return 0.30 * sin(2 * .pi * f * t) * exp(-local * 6)
        }

        // Música: 8 s en bucle (La menor, Fa, Do, Sol). La capa de melodía sube con el combo.
        let chords: [(root: Double, tones: [Double])] = [
            (110.00, [440.00, 523.25, 659.25]),
            (87.31, [349.23, 440.00, 523.25]),
            (130.81, [523.25, 659.25, 783.99]),
            (98.00, [392.00, 493.88, 587.33])
        ]
        let pattern = [0, 1, 2, 1, 0, 1, 2, 2]
        let base = Self.makeBuffer(format: format, seconds: 8.0) { t in
            let ci = min(3, Int(t / 2.0))
            let local = t - Double(ci) * 2.0
            let root = chords[ci].root
            let bl: Double = local.truncatingRemainder(dividingBy: 1.0)
            let w1: Double = 2.0 * Double.pi * root * t
            let tone: Double = 0.5 * sin(w1) + 0.18 * sin(2.0 * w1)
            let env: Double = exp(-bl * 2.6) * min(1.0, bl / 0.01)
            let bass: Double = tone * env
            let padTone: Double = sin(2.0 * w1) + 0.6 * sin(3.0 * w1)
            let pad: Double = padTone * 0.12 * sin(Double.pi * local / 2.0)
            let fade: Double = min(1.0, (8.0 - t) / 0.02)
            return (bass + pad) * fade
        }
        let lead = Self.makeBuffer(format: format, seconds: 8.0) { t in
            let ni = min(31, Int(t / 0.25))
            let tones = chords[min(3, ni / 8)].tones
            let f = tones[pattern[ni % 8]]
            let local: Double = t - Double(ni) * 0.25
            let env: Double = min(1.0, local / 0.004) * exp(-local * 10.0)
            let w: Double = 2.0 * Double.pi * f * t
            let tone: Double = 0.5 * sin(w) + 0.25 * sin(2.0 * w)
            let fade: Double = min(1.0, (8.0 - t) / 0.02)
            return tone * env * 0.5 * fade
        }
        if let base, let lead { musicBuffers = (base, lead) }

        engine.attach(player)
        engine.attach(varispeed)
        engine.attach(sfx)
        engine.attach(siren)
        engine.attach(wind)
        engine.connect(wind, to: engine.mainMixerNode, format: format)
        engine.attach(traffic)
        engine.attach(trafficSpeed)
        engine.connect(traffic, to: trafficSpeed, format: format)
        engine.connect(trafficSpeed, to: engine.mainMixerNode, format: format)
        engine.attach(sirenSpeed)
        engine.connect(siren, to: sirenSpeed, format: format)
        engine.connect(sirenSpeed, to: engine.mainMixerNode, format: format)
        engine.attach(musicBase)
        engine.attach(musicLead)
        engine.connect(musicBase, to: engine.mainMixerNode, format: format)
        engine.connect(musicLead, to: engine.mainMixerNode, format: format)
        engine.connect(player, to: varispeed, format: format)
        engine.connect(varispeed, to: engine.mainMixerNode, format: format)
        engine.connect(sfx, to: engine.mainMixerNode, format: format)
        player.scheduleBuffer(loop, at: nil, options: .loops, completionHandler: nil)
        if let windLoop { wind.scheduleBuffer(windLoop, at: nil, options: .loops, completionHandler: nil) }
        if let (b, l) = musicBuffers {
            musicBase.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
            musicLead.scheduleBuffer(l, at: nil, options: .loops, completionHandler: nil)
        }
        ready = true
    }

    func start() {
        guard ready else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        do {
            try engine.start()
            player.volume = 0.2
            sfx.volume = 0.8
            player.play()
            wind.volume = 0
            wind.play()
            sfx.play()
            musicBase.volume = 0.12
            musicLead.volume = 0
            if musicBuffers != nil {
                musicBase.play()
                musicLead.play()
            }
        } catch {
            ready = false
        }
    }

    /// 0 = parado, 1 = velocidad máxima.
    func setIntensity(_ x: Double) {
        guard ready, !muted else { return }
        let v = max(0, min(1, x))
        var target: Double
        if profile == 1 {
            target = 0.65 + 1.55 * v
        } else {
            // Caja de cambios de cinco marchas: el régimen sube dentro de cada marcha y cae al cambiar.
            let gears = 5.0
            let g = min(gears - 1, (v * gears).rounded(.down))
            if Int(g) != gear {
                if Int(g) > gear { shiftDip = 1 }
                gear = Int(g)
            }
            target = 0.70 + 0.80 * (v * gears - g) + 0.04 * g
        }
        currentRate += (Float(target) - currentRate) * (Float(target) > currentRate ? 0.35 : 0.18)
        shiftDip = max(0, shiftDip - 0.08)
        varispeed.rate = currentRate
        player.volume = Float(0.10 + 0.16 * v) * (1 - 0.55 * shiftDip)
        wind.volume = Float(0.015 + 0.16 * v * v)
    }

    /// 0 = solo la base, 1 = melodía a todo volumen (la sube el combo).
    func setMusicLevel(_ x: Double) {
        guard ready, !muted, musicBuffers != nil else { return }
        let v = max(0, min(1, x))
        musicLead.volume = Float(0.30 * v * v + 0.05 * v)
        musicBase.volume = Float(0.10 + 0.05 * v)
    }

    func play(_ effect: SoundEffect) {
        guard ready, !muted, let buffer = effects[effect] else { return }
        sfx.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !sfx.isPlaying { sfx.play() }
    }

    /// Empieza la sirena: 0 ambulancia, 1 policía, 2 bomberos.
    func startSiren(_ kind: Int) {
        guard ready, !muted, kind >= 0, kind < sirenBuffers.count else { return }
        siren.stop()
        siren.volume = 0
        siren.scheduleBuffer(sirenBuffers[kind], at: nil, options: .loops, completionHandler: nil)
        siren.play()
        sirenOn = true
    }

    /// Volumen (0...1) y efecto Doppler (1 = sin cambio) según dónde esté el vehículo.
    func updateSiren(volume: Double, doppler: Double) {
        guard ready, sirenOn else { return }
        siren.volume = muted ? 0 : Float(max(0, min(1, volume)) * 0.6)
        sirenSpeed.rate = Float(max(0.8, min(1.2, doppler)))
    }

    /// Motor del vehículo de tráfico más cercano: tipo (0 turismo, 1 camión, 2 moto), volumen y efecto Doppler.
    /// Con kind < 0 no hay ninguno cerca.
    func updateTraffic(kind: Int, volume: Double, doppler: Double) {
        guard ready, !muted, !trafficBuffers.isEmpty else { return }
        if kind < 0 || kind >= trafficBuffers.count {
            trafficVol = max(0, trafficVol - 0.08)
            traffic.volume = trafficVol
            return
        }
        if kind != trafficKind {
            traffic.stop()
            traffic.scheduleBuffer(trafficBuffers[kind], at: nil, options: .loops, completionHandler: nil)
            traffic.volume = trafficVol
            traffic.play()
            trafficKind = kind
        } else if !traffic.isPlaying {
            traffic.play()
        }
        let target = Float(max(0, min(1, volume)) * 0.35)
        trafficVol += (target - trafficVol) * 0.35
        traffic.volume = trafficVol
        trafficSpeed.rate = Float(max(0.8, min(1.25, doppler)))
    }

    func stopSiren() {
        guard sirenOn else { return }
        sirenOn = false
        siren.stop()
    }

    func setMuted(_ on: Bool) {
        muted = on
        guard ready else { return }
        if on {
            siren.volume = 0
            traffic.volume = 0
            wind.volume = 0
        }
        player.volume = on ? 0 : 0.2
        sfx.volume = on ? 0 : 0.8
        musicBase.volume = on ? 0 : 0.12
        musicLead.volume = 0
    }

    func stop() {
        guard ready else { return }
        player.stop()
        sfx.stop()
        siren.stop()
        traffic.stop()
        wind.stop()
        musicBase.stop()
        musicLead.stop()
        engine.stop()
        ready = false
    }
}
