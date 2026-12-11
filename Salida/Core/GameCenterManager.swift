import Foundation
import GameKit

/// Game Center: puntuaciones de la ruta diaria y de la partida libre.
/// Para que funcione hay que activar la capability "Game Center" en Xcode y crear
/// en App Store Connect los dos marcadores con los identificadores de abajo.
final class GameCenterManager: ObservableObject {
    static let shared = GameCenterManager()

    static let dailyBoard = "es.davidvazguijarro.salida.diario"
    static let freeBoard = "es.davidvazguijarro.salida.libre"

    @Published private(set) var authenticated = false
    private var started = false

    func authenticate() {
        guard !started else { return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.authenticated = GKLocalPlayer.local.isAuthenticated
            }
        }
    }

    func submit(score: Int, daily: Bool) async {
        guard GKLocalPlayer.local.isAuthenticated, score > 0 else { return }
        let board = daily ? Self.dailyBoard : Self.freeBoard
        _ = try? await GKLeaderboard.submitScore(
            score,
            context: 0,
            player: GKLocalPlayer.local,
            leaderboardIDs: [board]
        )
    }

    func showLeaderboards() {
        guard GKLocalPlayer.local.isAuthenticated else { return }
        GKAccessPoint.shared.trigger(state: .leaderboards) { }
    }
}
