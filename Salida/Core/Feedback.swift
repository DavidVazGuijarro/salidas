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
    }
}

// MARK: - Sonido

enum SoundEffect: Hashable {
    case nearMiss, crash, coin, exit, thud
}

/// Motor sintético (bucle de ondas graves cuyo tono sube con la velocidad)
/// más unos efectos cortos generados por código. No usa ningún archivo de audio.
final class EngineSound {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sfx = AVAudioPlayerNode()
    private let varispeed = AVAudioUnitVarispeed()
    private var effects: [SoundEffect: AVAudioPCMBuffer] = [:]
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

    init() {
        let sampleRate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        // Motor: 1 s = 60 ciclos exactos de 60 Hz, para que el bucle no haga clic.
        var noise = SplitMix64(seed: 7)
        guard let loop = Self.makeBuffer(format: format, seconds: 1.0, { t in
            var s = 0.55 * sin(2 * .pi * 60 * t)
            s += 0.30 * sin(2 * .pi * 120 * t)
            s += 0.18 * sin(2 * .pi * 180 * t)
            s += 0.07 * sin(2 * .pi * 300 * t)
            s += 0.03 * Double.random(in: -1...1, using: &noise)
            return s * 0.5
        }) else { return }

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

        engine.attach(player)
        engine.attach(varispeed)
        engine.attach(sfx)
        engine.connect(player, to: varispeed, format: format)
        engine.connect(varispeed, to: engine.mainMixerNode, format: format)
        engine.connect(sfx, to: engine.mainMixerNode, format: format)
        player.scheduleBuffer(loop, at: nil, options: .loops, completionHandler: nil)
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
            sfx.play()
        } catch {
            ready = false
        }
    }

    /// 0 = parado, 1 = velocidad máxima.
    func setIntensity(_ x: Double) {
        guard ready, !muted else { return }
        let v = max(0, min(1, x))
        varispeed.rate = Float(0.65 + 1.5 * v)
        player.volume = Float(0.10 + 0.16 * v)
    }

    func play(_ effect: SoundEffect) {
        guard ready, !muted, let buffer = effects[effect] else { return }
        sfx.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !sfx.isPlaying { sfx.play() }
    }

    func setMuted(_ on: Bool) {
        muted = on
        guard ready else { return }
        player.volume = on ? 0 : 0.2
        sfx.volume = on ? 0 : 0.8
    }

    func stop() {
        guard ready else { return }
        player.stop()
        sfx.stop()
        engine.stop()
        ready = false
    }
}
