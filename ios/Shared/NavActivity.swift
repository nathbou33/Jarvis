import Foundation
import ActivityKit

/// Ce que l'écran verrouillé et la Dynamic Island affichent pendant une sortie.
/// Fichier partagé entre l'app et l'extension de widgets.
struct LoopNavAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// « Tourne à droite sur Rue X », ou « Suis le tracé ».
        var instruction: String
        /// Symbole SF Symbols de la flèche.
        var symbol: String
        /// Distance jusqu'au prochain virage (« 120 m »).
        var turnDistance: String
        /// Distance restante (« 3,3 km »).
        var remaining: String
        /// Heure d'arrivée (« 19:42 »).
        var arrival: String
        /// Début de la sortie, décalé des pauses : le chrono défile tout seul.
        var timerStart: Date
        var paused: Bool
        var elapsed: String
        /// Part du parcours faite (0…1).
        var progress: Double
    }

    /// « Course · 8 km »
    var title: String
}
