import SwiftUI

/// Yanga timer and music, at the top of the workout.
struct GymToolsBar: View {
    var body: some View {
        HStack(spacing: 10) {
            YangaCard()
            MusicCard()
        }
    }
}

/// One Yanga every 20 minutes: tap when you take one, a notification says when you can go back.
struct YangaCard: View {
    private let timer = DrinkTimer.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = (timer.availableAt ?? ctx.date).timeIntervalSince(ctx.date)
            Button {
                if left <= 0 { timer.took(); Haptic.success() }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Yanga", systemImage: "drop.fill").font(.caption.weight(.heavy)).foregroundStyle(JarvisPalette.cyan)
                    if left > 0 {
                        Text(Fmt.clock(left)).mono(22, .heavy).foregroundStyle(.white)
                        Text("avant la prochaine").font(.caption2).foregroundStyle(.secondary)
                    } else {
                        Text("Dispo !").font(.headline).foregroundStyle(JarvisPalette.green)
                        Text("Touche quand tu te sers").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .glass(cornerRadius: 16, tint: left > 0 ? JarvisPalette.cyan : JarvisPalette.green)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { timer.took() } label: { Label("Je viens d'en prendre une", systemImage: "drop") }
                if left > 0 { Button(role: .destructive) { timer.cancel() } label: { Label("Arrêter le minuteur", systemImage: "xmark") } }
            }
            .accessibilityLabel(left > 0 ? "Yanga disponible dans \(Int(left / 60)) minutes" : "Yanga disponible, touche quand tu te sers")
        }
    }
}

/// Music: Apple Music controls inside the app, or a shortcut to Spotify, Deezer…
struct MusicCard: View {
    private let music = MusicService.shared
    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(music.app.name, systemImage: music.app.symbol).font(.caption.weight(.heavy)).foregroundStyle(JarvisPalette.gold)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Menu {
                    ForEach(MusicApp.allCases) { a in
                        Button { music.app = a; music.open(a) } label: { Text(a.name) }
                    }
                    Button { showSettings = true } label: { Label("Réglages musique", systemImage: "gearshape") }
                } label: {
                    Image(systemName: "ellipsis").font(.caption).foregroundStyle(.secondary).frame(width: 24, height: 20)
                }
                .accessibilityLabel("Choisir l'app de musique")
            }
            if music.app == .appleMusic && music.authorized {
                Text(music.title.isEmpty ? "Rien en lecture" : music.title).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                HStack(spacing: 14) {
                    Button { music.previous() } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Précédent")
                    Button { music.togglePlay() } label: { Image(systemName: music.isPlaying ? "pause.fill" : "play.fill") }
                        .accessibilityLabel(music.isPlaying ? "Pause" : "Lecture")
                    Button { music.next() } label: { Image(systemName: "forward.fill") }.accessibilityLabel("Suivant")
                }
                .font(.subheadline)
                .foregroundStyle(JarvisPalette.gold)
                .buttonStyle(.plain)
            } else {
                Button { music.open() } label: {
                    Text("Ouvrir").font(.headline).foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                Text("Reviens avec le bouton en haut à gauche").font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glass(cornerRadius: 16, tint: JarvisPalette.gold)
        .task {
            while !Task.isCancelled {
                music.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form { MusicSettingsSection() }
                    .scrollContentBackground(.hidden)
                    .background(JarvisBackground())
                    .navigationTitle("Musique")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { showSettings = false } } }
            }
        }
    }
}

/// Settings › Musique & Yanga.
struct MusicSettingsSection: View {
    @AppStorage(MusicService.autoKey) private var auto = false
    @AppStorage(DrinkTimer.minutesKey) private var yanga = 20
    @State private var playlists: [(id: UInt64, name: String, count: Int)] = []
    @State private var playlist: UInt64 = 0
    private let music = MusicService.shared

    var body: some View {
        Section {
            Picker("App de musique", selection: Binding(get: { music.app }, set: { music.app = $0 })) {
                ForEach(MusicApp.allCases) { Text($0.name).tag($0) }
            }
            Toggle("Lancer la musique au début de la séance", isOn: $auto)
            if music.app == .appleMusic {
                if music.authorized {
                    Picker("Playlist de séance", selection: $playlist) {
                        Text("Aucune").tag(UInt64(0))
                        ForEach(playlists, id: \.id) { p in Text("\(p.name) (\(p.count))").tag(p.id) }
                    }
                    .onChange(of: playlist) { music.playlistID = playlist == 0 ? nil : playlist }
                } else {
                    Button("Autoriser l'accès à Apple Music") { music.requestAccess { _ in load() } }
                }
            }
            Button("Ouvrir \(music.app.name)") { music.open() }
        } header: {
            Text("Musique")
        } footer: {
            Text("Apple Music se pilote directement depuis la séance (lecture, pause, suivant) avec ta playlist de séance. Spotify, Deezer, YouTube Music et SoundCloud s'ouvrent en un geste ; tu les contrôles ensuite depuis l'écran verrouillé ou le Centre de contrôle.")
        }
        .onAppear(perform: load)
        Section {
            Stepper("Une boisson toutes les \(yanga) min", value: $yanga, in: 5...60, step: 5)
        } header: {
            Text("Yanga")
        } footer: {
            Text("Pendant la séance, touche « Yanga » quand tu te sers : une notification te prévient quand tu peux aller en rechercher.")
        }
    }

    private func load() {
        playlists = music.playlists()
        playlist = music.playlistID ?? 0
    }
}
