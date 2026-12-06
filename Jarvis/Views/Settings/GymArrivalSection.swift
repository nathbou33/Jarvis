import SwiftUI
import CoreLocation

/// Settings › Arrivée à la salle.
struct GymArrivalSection: View {
    @ObservedObject private var arrival = GymArrival.shared

    var body: some View {
        Section {
            Toggle("Détecter mon arrivée", isOn: Binding(get: { arrival.enabled }, set: { arrival.setEnabled($0) }))
                .tint(JarvisPalette.cyan)
            Button {
                arrival.saveCurrentPositionAsGym()
            } label: {
                Label(arrival.gym == nil ? "Je suis à ma salle : enregistrer sa position" : "Je suis à ma salle : mettre à jour sa position",
                      systemImage: "location.fill")
            }
            if let s = arrival.status {
                Text(s).font(.caption).foregroundStyle(.secondary)
            }
            if arrival.enabled && arrival.gym != nil && arrival.authorization != .authorizedAlways {
                Label("Pour que ça marche Titan fermé : Réglages iPhone › Titan › Position › « Toujours ».", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            if let last = arrival.lastArrival {
                Text("Dernière arrivée : \(last.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text("Arrivée à la salle")
        } footer: {
            Text("Une fois, à l'intérieur de ta salle, touche « Je suis à ma salle ». Ensuite, quand tu arrives, ton iPhone te prévient et Titan note ton heure d'arrivée : tu n'as plus qu'à donner ton heure de départ. Batterie quasi pas utilisée, rien n'est envoyé sur internet.")
        }
    }
}
