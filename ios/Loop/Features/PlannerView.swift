import SwiftUI

/// Étape 1 : départ, sport, objectif et type de parcours.
struct PlannerView: View {
    @Environment(AppModel.self) private var model
    @State private var editingMusic = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StartRow()
            if model.showStartOptions {
                StartOptions()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            ViaSection()

            if let weather = model.weather {
                WeatherRow(weather: weather, advice: model.weatherAdvice)
            }

            Picker("Sport", selection: Binding(get: { model.sport }, set: { model.setSport($0) })) {
                ForEach(Sport.allCases) { sport in
                    Text("\(sport.emoji) \(sport.label)").tag(sport)
                }
            }
            .pickerStyle(.segmented)
            .padding(.top, 2)

            GoalCard()

            if let warning = model.targetWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.orange)
            }

            Picker("Type de parcours", selection: Binding(get: { model.routeType }, set: { model.setRouteType($0) })) {
                Text("Boucle").tag(RouteType.loop)
                Text("Aller-retour").tag(RouteType.outAndBack)
            }
            .pickerStyle(.segmented)

            if !model.activities.isEmpty {
                Toggle(isOn: Binding(get: { model.settings.explore }, set: { model.setExplore($0) })) {
                    Label {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Explorer de nouvelles rues").font(.subheadline.weight(.semibold))
                            Text("Loop évite les rues de tes sorties passées").font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                    }
                }
                .tint(Theme.accent)
            }

            Button {
                editingMusic = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "music.note")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(model.settings.musicApp?.tint ?? Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Musique").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(model.musicSummary + (model.settings.autoMusic ? " · au départ" : ""))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(10)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                model.generate()
            } label: {
                HStack(spacing: 10) {
                    if model.generating {
                        ProgressView().tint(.white)
                        Text("Calcul des parcours…")
                    } else {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                        Text("Tracer mes parcours")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.generating)
            .overlay(alignment: .bottomLeading) {
                if model.generating {
                    GeometryReader { geo in
                        Capsule()
                            .fill(.white.opacity(0.6))
                            .frame(width: geo.size.width * model.progress, height: 3)
                            .animation(.easeOut(duration: 0.4), value: model.progress)
                    }
                    .frame(height: 3)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 5)
                    .allowsHitTesting(false)
                }
            }
            .padding(.top, 4)
        }
        .animation(.spring(duration: 0.3), value: model.showStartOptions)
        .animation(.spring(duration: 0.3), value: model.vias.count)
        .sheet(isPresented: $editingMusic) {
            MusicSettingsView()
                .presentationDetents([.medium, .large])
        }
    }
}

// MARK: - Objectif

/// L'objectif en gros chiffres : boutons − / +, raccourcis, et ce que ça donne.
struct GoalCard: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 14) {
            Picker("Objectif", selection: Binding(get: { model.goalMode }, set: { model.setGoalMode($0) })) {
                ForEach(GoalMode.allCases) { mode in Text(mode.label).tag(mode) }
            }
            .pickerStyle(.segmented)

            switch model.goalMode {
            case .distance:
                valueRow(.distance, title: "Distance", value: model.distanceValueText, unit: "km", big: true)
                distancePresets
                Divider()
                valueRow(.pace, title: paceTitle, value: model.paceValue.0, unit: model.paceValue.1, big: false)
            case .duration:
                valueRow(.duration, title: "Durée", value: model.durationValue.0, unit: model.durationValue.1, big: true)
                durationPresets
                Divider()
                valueRow(.pace, title: paceTitle, value: model.paceValue.0, unit: model.paceValue.1, big: false)
            case .chrono:
                valueRow(.distance, title: "Distance", value: model.distanceValueText, unit: "km", big: true)
                distancePresets
                Divider()
                valueRow(.duration, title: "Temps visé", value: model.durationValue.0, unit: model.durationValue.1, big: false)
            }

            if !model.goalSummary.isEmpty {
                Text(model.goalSummary)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.accent)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText())
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.snappy, value: model.goalMode)
    }

    private var paceTitle: String { model.sport.usesPace ? "Allure" : "Vitesse" }

    @ViewBuilder
    private func valueRow(_ field: TargetField, title: String, value: String, unit: String, big: Bool) -> some View {
        HStack(spacing: 12) {
            StepButton(symbol: "minus", label: "Diminuer \(title.lowercased())") { model.step(field, -1) }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if model.editing == field {
                    HStack(spacing: 8) {
                        TextField("", text: Binding(get: { model.editText }, set: { model.editText = $0 }))
                            .keyboardType(field == .distance || (field == .pace && !model.sport.usesPace) ? .decimalPad : .numbersAndPunctuation)
                            .font(.system(size: big ? 36 : 24, weight: .bold, design: .rounded).monospacedDigit())
                            .multilineTextAlignment(.center)
                            .frame(width: 110)
                            .focused($focused)
                            .submitLabel(.done)
                            .onSubmit { model.commitEdit() }
                            .onAppear { focused = true }
                        Button("OK") { model.commitEdit() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                } else {
                    Button {
                        model.beginEdit(field)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(value)
                                .font(.system(size: big ? 46 : 28, weight: .bold, design: .rounded).monospacedDigit())
                                .contentTransition(.numericText())
                            if !unit.isEmpty {
                                Text(unit)
                                    .font(big ? .title3.weight(.semibold) : .headline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) : \(value) \(unit). Touche pour saisir une valeur.")
                }
            }
            Spacer(minLength: 0)
            StepButton(symbol: "plus", label: "Augmenter \(title.lowercased())") { model.step(field, 1) }
        }
        .animation(.snappy(duration: 0.2), value: value)
    }

    private var distancePresets: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.sport.distancePresets, id: \.self) { km in
                    PresetChip(title: presetLabel(km), isSelected: abs(model.target.distanceKm - km) < 0.05) {
                        model.preset(distanceKm: km)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var durationPresets: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.sport.durationPresets, id: \.self) { minutes in
                    PresetChip(title: Format.duration(minutes * 60), isSelected: abs(model.target.durationSec - minutes * 60) < 30) {
                        model.preset(durationMin: minutes)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func presetLabel(_ km: Double) -> String {
        if model.sport == .run && abs(km - 21.1) < 0.01 { return "Semi" }
        if model.sport == .run && abs(km - 42.2) < 0.01 { return "Marathon" }
        return "\(AppModel.kmText(km)) km"
    }
}

// MARK: - Départ

struct StartRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.accent)
                .frame(width: 12, height: 12)
                .padding(4)
                .background(Circle().fill(Theme.accent.opacity(0.2)))
            VStack(alignment: .leading, spacing: 1) {
                Text("Départ").font(.caption).foregroundStyle(.secondary)
                Text(model.locating ? "Recherche de ta position…" : (model.start?.label ?? "Choisis un point de départ"))
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(model.showStartOptions ? "Fermer" : "Changer") {
                model.showStartOptions.toggle()
            }
            .font(.body.weight(.semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct StartOptions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Adresse, lieu, ville…", text: $model.searchQuery)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit {
                        if let first = model.searchResults.first { model.choose(first) }
                    }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .task(id: model.searchQuery) {
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { return }
                await model.search()
            }

            if !model.searchResults.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.searchResults) { hit in
                        Button {
                            model.choose(hit)
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(hit.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text(hit.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(title: "Ma position", symbol: "location.fill") { model.useCurrentLocation() }
                    Chip(title: "Domicile", symbol: "house.fill") { model.useHome() }
                        .disabled(!model.hasHome)
                    Chip(title: "Sur la carte", symbol: "hand.point.up.left.fill") { model.beginPicking() }
                }
            }

            Button(model.isStartHome ? "Ce départ est ton domicile" : "Définir ce départ comme domicile") {
                model.saveStartAsHome()
            }
            .font(.footnote.weight(.semibold))
            .disabled(model.start == nil || model.isStartHome)
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(uiColor: .separator), lineWidth: 0.5))
    }
}
