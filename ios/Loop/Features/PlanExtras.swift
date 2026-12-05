import SwiftUI

// MARK: - Points de passage

/// « Passer par… » : jusqu'à 3 endroits, choisis par adresse ou sur la carte.
struct ViaSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(model.vias.enumerated()), id: \.offset) { i, via in
                HStack(spacing: 10) {
                    Text("\(i + 1)")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.orange))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Passer par").font(.caption).foregroundStyle(.secondary)
                        Text(via.label).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button {
                        withAnimation { model.removeVia(at: i) }
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Retirer ce point de passage")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if model.addingVia {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Parc, monument, adresse…", text: $model.viaQuery)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit { if let first = model.viaResults.first { model.chooseVia(first) } }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .task(id: model.viaQuery) {
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        guard !Task.isCancelled else { return }
                        await model.searchVia()
                    }
                    ForEach(model.viaResults) { hit in
                        Button {
                            model.chooseVia(hit)
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(hit.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text(hit.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack {
                        Chip(title: "Toucher la carte", symbol: "hand.point.up.left.fill") { model.beginPicking(.via) }
                        Spacer()
                        Button("Annuler") { model.addingVia = false }.font(.subheadline.weight(.semibold))
                    }
                }
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(uiColor: .separator), lineWidth: 0.5))
            } else if model.vias.count < AppModel.maxVias {
                Button {
                    model.addingVia = true
                } label: {
                    Label(model.vias.isEmpty ? "Passer par un endroit précis" : "Ajouter un autre point", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
    }
}

// MARK: - Météo

struct WeatherRow: View {
    let weather: Weather
    let advice: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: weather.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.title2)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(weather.temperature.rounded())) °C · \(weather.summary)")
                    .font(.subheadline.weight(.semibold))
                Text("ressenti \(Int(weather.feelsLike.rounded())) °C · vent \(Int(weather.wind.rounded())) km/h · pluie \(weather.rainChance) %")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let advice {
                    Text(advice).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Musique

/// Choix de l'appli de musique et de la playlist de sortie.
struct MusicSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var app: MusicApp?
    @State private var link = ""
    @State private var autoStart = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(MusicApp.allCases) { a in
                        Button {
                            app = a
                        } label: {
                            HStack {
                                Image(systemName: "music.note")
                                    .foregroundStyle(.white)
                                    .frame(width: 30, height: 30)
                                    .background(a.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                Text(a.label).foregroundStyle(.primary)
                                Spacer()
                                if app == a { Image(systemName: "checkmark").foregroundStyle(Theme.accent).fontWeight(.bold) }
                            }
                        }
                    }
                } header: {
                    Text("Ton appli de musique")
                }

                Section {
                    TextField("Lien de ta playlist (facultatif)", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: link) { _, l in
                            if let detected = MusicApp.detect(l) { app = detected }
                        }
                    Toggle("Lancer la musique quand je démarre", isOn: $autoStart)
                        .tint(Theme.accent)
                } header: {
                    Text("Ma playlist de sortie")
                } footer: {
                    Text("Dans ton appli de musique : Partager › Copier le lien, puis colle-le ici. Pendant la sortie, Loop baisse le volume de la musique le temps des annonces vocales, et le suivi GPS continue quand tu passes dans ton appli de musique.")
                }

                Section {
                    Button("Ouvrir maintenant") {
                        MusicLauncher.launch(app: app, playlist: link)
                    }
                    .disabled(app == nil && link.isEmpty)
                }
            }
            .navigationTitle("Musique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        model.setMusic(app: app, playlist: link, autoStart: autoStart)
                        dismiss()
                    }
                }
            }
            .onAppear {
                app = model.settings.musicApp
                link = model.settings.playlistURL
                autoStart = model.settings.autoMusic
            }
        }
    }
}

// MARK: - Sécurité et guidage

/// Proche à prévenir, fantôme, carte de nuit, voix et guidage.
struct RunOptionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var phone = ""
    @State private var notify = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Prénom (ex. Maman)", text: $name)
                        .textContentType(.name)
                    TextField("Numéro de téléphone", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    Toggle("Le prévenir quand je pars", isOn: $notify)
                        .tint(Theme.accent)
                        .disabled(phone.filter(\.isNumber).isEmpty)
                } header: {
                    Text("Proche à prévenir")
                } footer: {
                    Text("Au départ, Loop prépare un message avec ton parcours et l’heure de retour prévue. Pendant la sortie, le bouton SOS envoie ta position en un geste ou appelle le 112. Si tu restes immobile 5 minutes sans pause, Loop te demande si tout va bien.")
                }

                Section {
                    Toggle(isOn: Binding(get: { model.guidanceEnabled }, set: { model.guidanceEnabled = $0 })) {
                        Label("Guidage virage par virage", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    }
                    Toggle(isOn: Binding(get: { model.voiceEnabled }, set: { model.voiceEnabled = $0 })) {
                        Label("Annonces vocales", systemImage: "speaker.wave.2.fill")
                    }
                    Toggle(isOn: Binding(get: { model.settings.ghost }, set: { model.settings.ghost = $0; model.saveSettings() })) {
                        Label("Fantôme à l’allure visée", systemImage: "figure.run")
                    }
                    Toggle(isOn: Binding(get: { model.settings.nightMap }, set: { model.settings.nightMap = $0; model.saveSettings() })) {
                        Label("Carte sombre la nuit", systemImage: "moon.fill")
                    }
                } header: {
                    Text("Pendant la sortie")
                } footer: {
                    Text("Le fantôme court pile à ton allure visée : tu vois sur la carte si tu es devant ou derrière.")
                }
                .tint(Theme.accent)
            }
            .navigationTitle("Sécurité et guidage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        model.setSafety(name: name, phone: phone, notify: notify)
                        dismiss()
                    }
                }
            }
            .onAppear {
                name = model.settings.safetyName
                phone = model.settings.safetyPhone
                notify = model.settings.safetyNotify
            }
        }
    }
}

/// Rappel de la séance choisie dans l'onglet Coach.
struct PendingWorkoutRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let pending = model.pendingWorkout {
            HStack(spacing: 12) {
                Image(systemName: pending.workout.symbol)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(WorkoutStyle.color(pending.workout.isStructured ? .work : .steady), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Séance : \(pending.workout.title)").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("Loop te guidera étape par étape").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    model.pendingWorkout = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retirer la séance")
            }
            .padding(10)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Ligne de réglage avec icône, titre et résumé (Musique, Sécurité…).
struct SettingRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
