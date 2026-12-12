import SwiftUI
import SceneKit
import SpriteKit

/// Vista 3D de la partida (cámara de persecución).
/// La simulación sigue en la escena de SpriteKit, que se mantiene viva detrás
/// del 3D con su tamaño de diseño; aquí solo se dibuja y se recogen los gestos.
struct Game3DView: View {
    @ObservedObject var session: GameSession
    @StateObject private var renderer: Renderer3D
    @State private var fired = false
    @AppStorage("salida.swipe") private var swipe = 22.0

    init(session: GameSession) {
        self.session = session
        _renderer = StateObject(wrappedValue: Renderer3D(game: session.scene))
    }

    var body: some View {
        GeometryReader { geo in
            SceneView(
                scene: renderer.scene,
                pointOfView: renderer.cameraNode,
                options: [.rendersContinuously],
                preferredFramesPerSecond: 60,
                antialiasingMode: .multisampling4X
            )
            .overlay {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(controls(width: geo.size.width))
                    .accessibilityLabel("Zona de juego")
                    .accessibilityHint("Desliza a los lados para cambiar de carril, hacia arriba para saltar y hacia abajo para agacharte")
            }
            .onChange(of: session.paused) { _, paused in
                renderer.setPaused(paused)
            }
            .background(alignment: .center) {
                SpriteView(scene: session.scene, isPaused: session.paused)
                    .frame(width: 390, height: 844)
                    .allowsHitTesting(false)
            }
        }
    }

    private func controls(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !fired else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                let threshold = CGFloat(swipe)
                if dy < -threshold && abs(dy) > abs(dx) {
                    fired = true
                    session.scene.requestJump()
                } else if dy > threshold && abs(dy) > abs(dx) {
                    fired = true
                    session.scene.requestDuck()
                } else if abs(dx) > threshold {
                    fired = true
                    session.scene.requestMove(dx < 0 ? -1 : 1)
                }
            }
            .onEnded { value in
                if !fired && abs(value.translation.width) < 10 && abs(value.translation.height) < 10 {
                    if session.scene.isDying {
                        session.scene.skipDeath()
                    } else {
                        session.scene.requestMove(value.location.x < width / 2 ? -1 : 1)
                    }
                }
                fired = false
            }
    }
}
