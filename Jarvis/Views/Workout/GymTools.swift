import SwiftUI
import MediaPlayer
import AVKit

/// Yanga timer and music, at the top of the workout.
struct GymToolsBar: View {
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                YangaCard()
                MusicCard()
            }
            MusicVolumeBar()
        }
    }
}

/// System volume (works for every app, Deezer included) and the audio output (AirPods, speaker…).
struct MusicVolumeBar: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.wave.2.fill").font(.caption).foregroundStyle(JarvisPalette.gold)
            SystemVolumeSlider().frame(height: 30)
            AudioRoutePicker().frame(width: 30, height: 30)
                .accessibilityLabel("Choisir la sortie audio")
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .glass(cornerRadius: 14, tint: JarvisPalette.gold)
    }
}

struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let v = MPVolumeView(frame: .zero)
        v.tintColor = UIColor(JarvisPalette.gold)
        return v
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

struct AudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = UIColor(JarvisPalette.gold)
        v.activeTintColor = UIColor(JarvisPalette.cyan)
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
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
    @State private var showGuide = false

    private func controls(previous: @escaping () -> Void, play: @escaping () -> Void, next: @escaping () -> Void, playing: Bool) -> some View {
        HStack(spacing: 16) {
            Button(action: previous) { Image(systemName: "backward.fill") }.accessibilityLabel("Précédent")
            Button(action: play) { Image(systemName: playing ? "pause.fill" : "play.fill") }
                .accessibilityLabel(playing ? "Pause" : "Lecture")
            Button(action: next) { Image(systemName: "forward.fill") }.accessibilityLabel("Suivant")
        }
        .font(.title3)
        .foregroundStyle(JarvisPalette.gold)
        .buttonStyle(.plain)
    }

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
                controls(previous: { music.previous() }, play: { music.togglePlay() }, next: { music.next() }, playing: music.isPlaying)
            } else if music.shortcutsReady {
                HStack(spacing: 6) {
                    Text("Pilotée d'ici").font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                    Button { music.open() } label: { Image(systemName: "arrow.up.forward.app").font(.caption) }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("Ouvrir \(music.app.name)")
                }
                controls(previous: { music.remote(.previous) }, play: { music.remote(.playPause) }, next: { music.remote(.next) }, playing: music.remotePlaying)
            } else {
                HStack(spacing: 12) {
                    Button { music.open() } label: { Text("Ouvrir").font(.headline).foregroundStyle(.white) }
                        .buttonStyle(.plain)
                    Button { showGuide = true } label: { Label("Piloter d'ici", systemImage: "playpause.fill").font(.caption.weight(.bold)) }
                        .buttonStyle(.plain).foregroundStyle(JarvisPalette.gold)
                }
                Text("Lance ta playlist, puis pilote-la depuis Titan").font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            if let err = music.remoteError {
                Text(err).font(.caption2).foregroundStyle(JarvisPalette.red).lineLimit(3)
                    .onTapGesture { showGuide = true }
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
        .sheet(isPresented: $showGuide) { MusicShortcutsGuide() }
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
    @State private var showGuide = false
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
            if music.app != .appleMusic {
                Button { showGuide = true } label: {
                    Label(music.shortcutsReady ? "Boutons ⏮ ⏯ ⏭ activés (revoir)" : "Piloter \(music.app.name) depuis Titan", systemImage: "playpause.fill")
                }
            }
            Button("Ouvrir \(music.app.name)") { music.open() }
        } header: {
            Text("Musique")
        } footer: {
            Text("Apple Music se pilote directement depuis la séance (lecture, pause, suivant) avec ta playlist de séance. Pour Deezer, Spotify, YouTube Music et SoundCloud, les boutons ⏮ ⏯ ⏭ de Titan passent par l'app Raccourcis (réglage de 2 minutes, une seule fois). Le volume et la sortie audio se règlent dans la séance.")
        }
        .onAppear(perform: load)
        .sheet(isPresented: $showGuide) { MusicShortcutsGuide() }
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

/// One-time setup so Titan can pause / skip Deezer, Spotify… from inside the app.
struct MusicShortcutsGuide: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    private let music = MusicService.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Apple interdit à une app de contrôler directement la musique d'une autre app (Deezer, Spotify…). L'app Raccourcis d'Apple, elle, en a le droit : on crée 3 petits raccourcis une seule fois (2 minutes), et les boutons ⏮ ⏯ ⏭ de Titan pilotent ta musique. L'écran Raccourcis apparaît une fraction de seconde puis tu reviens dans Titan.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    Card {
                        HUDLabel("À faire une fois")
                        step(1, "Ouvre l'app Raccourcis (bouton ci-dessous) et touche + en haut à droite.")
                        step(2, "Touche « Ajouter une action », cherche « pause » et choisis « \(MusicService.Remote.playPause.action) ».")
                        step(3, "Touche le nom en haut, « Renommer », et écris exactement : \(MusicService.Remote.playPause.rawValue). Touche OK.")
                        step(4, "Recommence avec l'action « \(MusicService.Remote.next.action) » (cherche « suivant ») nommée : \(MusicService.Remote.next.rawValue).")
                        step(5, "Et l'action « \(MusicService.Remote.previous.action) » (cherche « précédent ») nommée : \(MusicService.Remote.previous.rawValue).")
                        step(6, "Lance ta musique dans \(music.app.name), reviens ici et touche « Tester » : la musique doit se mettre en pause.")
                        Text("La première fois, iOS peut demander d'autoriser Titan à lancer des raccourcis : réponds « Toujours autoriser ».")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button { if let u = URL(string: "shortcuts://create-shortcut") { openURL(u) } } label: {
                        Label("Ouvrir Raccourcis", systemImage: "square.stack.3d.up.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                    Button { music.remote(.playPause) } label: { Label("Tester", systemImage: "playpause.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.neon(JarvisPalette.gold, filled: false))
                    if let err = music.remoteError { Text(err).font(.caption).foregroundStyle(JarvisPalette.red) }
                    Button {
                        music.shortcutsReady = true
                        dismiss()
                    } label: { Label("C'est fait, ça marche", systemImage: "checkmark").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.green))
                    Text("Le volume et la sortie (AirPods, enceinte) se règlent directement dans Titan, sans raccourci. Sur l'Apple Watch, la page Musique de Titan contrôle aussi Deezer.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("Piloter ma musique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").mono(13, .bold).foregroundStyle(JarvisPalette.ink)
                .frame(width: 22, height: 22).background(JarvisPalette.cyan, in: Circle())
            Text(text).font(.subheadline).foregroundStyle(.white)
        }
    }
}
