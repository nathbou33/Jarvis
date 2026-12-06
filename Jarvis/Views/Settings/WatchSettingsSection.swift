import SwiftUI

/// Réglages › Apple Watch: shows where the iPhone ↔ Watch link stops, and how to fix it.
struct WatchSettingsSection: View {
    @State private var status = PhoneConnectivity.shared.status
    @State private var sent = false
    @State private var guide = false

    var body: some View {
        Section {
            row("Montre jumelée à cet iPhone", status.paired)
            row("App Titan installée sur la montre", status.installed)
            row("Montre joignable maintenant", status.reachable, optional: true)
            if let fix {
                Label(fix, systemImage: "wrench.and.screwdriver")
                    .font(.caption).foregroundStyle(JarvisPalette.gold)
            }
            Button {
                WorkoutEngine.current?.resendToWatch()
                sent = true
                status = PhoneConnectivity.shared.status
            } label: {
                Label(sent ? "Envoyé à la montre ✓" : "Envoyer mes données à la montre", systemImage: "applewatch.radiowaves.left.and.right")
            }
            .disabled(!status.installed)
            Button { guide = true } label: { Label("Ça ne marche pas sur ma montre", systemImage: "questionmark.circle") }
        } header: {
            Text("Apple Watch")
        } footer: {
            Text("Sur la montre, Titan montre ta semaine, lance une séance, valide tes séries, la démo de l'exercice, le minuteur Yanga et la musique.")
        }
        .onAppear { status = PhoneConnectivity.shared.status }
        .sheet(isPresented: $guide) { WatchHelpSheet(status: status) }
    }

    private var fix: String? {
        if !status.supported { return "Cet appareil ne gère pas l'Apple Watch." }
        if !status.paired { return "Aucune montre jumelée : ouvre l'app Watch de l'iPhone et jumelle ta montre." }
        if !status.installed { return "Titan n'est pas sur la montre : touche « Ça ne marche pas sur ma montre » pour l'installer." }
        if !status.reachable { return "Ouvre Titan sur la montre (montre déverrouillée, Bluetooth activé), puis touche « Envoyer »." }
        return nil
    }

    private func row(_ title: String, _ ok: Bool, optional: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: ok ? "checkmark.circle.fill" : (optional ? "minus.circle" : "xmark.circle.fill"))
                .foregroundStyle(ok ? JarvisPalette.green : (optional ? Color.secondary : JarvisPalette.red))
        }
    }
}

/// Step by step, from the most common cause.
struct WatchHelpSheet: View {
    let status: PhoneConnectivity.Status
    @Environment(\.dismiss) private var dismiss

    private var steps: [(String, String)] {
        [
            ("1. Mode développeur sur la montre",
             "Sur la montre : Réglages › Confidentialité et sécurité › Mode développeur › active-le. La montre redémarre : confirme. Sans ça, une app installée depuis Xcode ne s'ouvre pas sur la montre."),
            ("2. Installer depuis Xcode sur la montre",
             "Mac branché à l'iPhone, montre déverrouillée et au poignet. En haut d'Xcode, à gauche du ▶︎ : choisis le schéma « JarvisWatch », puis à droite ta montre (« Apple Watch de … via iPhone »). Touche ▶︎. La première fois, Xcode prépare la montre : ça peut prendre 5 à 10 minutes, laisse faire."),
            ("3. Ou depuis l'iPhone",
             "App Watch de l'iPhone › onglet Ma montre › descends jusqu'à « Titan » › Installer. Si Titan n'est pas dans la liste, fais l'étape 2."),
            ("4. Équipe de signature",
             "Dans Xcode, cible « JarvisWatch » › Signing & Capabilities : la même Team que l'app iPhone. Si Xcode affiche une erreur rouge, envoie-moi le texte exact."),
            ("5. Ouvrir Titan sur la montre",
             "Ouvre Titan sur la montre, accepte Santé et notifications, puis ici touche « Envoyer mes données à la montre ». Ta semaine et ta séance apparaissent."),
            ("Compte Apple gratuit ?",
             "Une app installée avec un compte gratuit expire au bout de 7 jours (sur l'iPhone comme sur la montre) : relance ▶︎ dans Xcode chaque semaine. Et pas plus de 3 apps installées ainsi à la fois."),
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Où ça bloque") {
                    Label(status.paired ? "Montre jumelée" : "Montre non jumelée", systemImage: status.paired ? "checkmark.circle.fill" : "xmark.circle.fill")
                    Label(status.installed ? "Titan est installé sur la montre" : "Titan n'est pas installé sur la montre",
                          systemImage: status.installed ? "checkmark.circle.fill" : "xmark.circle.fill")
                }
                ForEach(steps.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(steps[i].0).font(.headline)
                        Text(steps[i].1).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                Section {
                    Button("Ouvrir l'app Watch") {
                        if let url = URL(string: "itms-watchs://") { UIApplication.shared.open(url) }
                    }
                }
            }
            .navigationTitle("Titan sur la montre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }
}
