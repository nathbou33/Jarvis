import SwiftUI

/// Étape 1 : départ, sport, objectif (distance / durée / allure) et type de parcours.
struct PlannerView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focus: InputField?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StartRow()
            if model.showStartOptions {
                StartOptions()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            SectionLabel(title: "Sport")
            Picker("Sport", selection: Binding(get: { model.sport }, set: { model.setSport($0) })) {
                ForEach(Sport.allCases) { sport in
                    Text("\(sport.emoji) \(sport.label)").tag(sport)
                }
            }
            .pickerStyle(.segmented)

            SectionLabel(title: "Objectif", help: "remplis deux valeurs, la troisième se calcule")
            HStack(alignment: .top, spacing: 8) {
                TargetCard(title: "Distance", isAuto: model.computedField == .distance) {
                    NumberField(field: .distance, placeholder: "5", focus: $focus)
                    UnitLabel("km")
                }
                TargetCard(title: "Durée", isAuto: model.computedField == .duration) {
                    NumberField(field: .hours, placeholder: "0", focus: $focus)
                    UnitLabel("h")
                    NumberField(field: .minutes, placeholder: "30", focus: $focus)
                    UnitLabel("min")
                }
                TargetCard(title: model.sport.usesPace ? "Allure" : "Vitesse", isAuto: model.computedField == .pace, footnote: model.paceHint) {
                    if model.sport.usesPace {
                        NumberField(field: .paceMin, placeholder: "6", focus: $focus)
                        UnitLabel(":")
                        NumberField(field: .paceSec, placeholder: "00", focus: $focus)
                        UnitLabel("/km")
                    } else {
                        NumberField(field: .speed, placeholder: "20", focus: $focus)
                        UnitLabel("km/h")
                    }
                }
            }

            if let warning = model.targetWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.orange)
            }

            SectionLabel(title: "Type de parcours")
            Picker("Type de parcours", selection: Binding(get: { model.routeType }, set: { model.setRouteType($0) })) {
                Text("Boucle").tag(RouteType.loop)
                Text("Aller-retour").tag(RouteType.outAndBack)
            }
            .pickerStyle(.segmented)

            Button {
                focus = nil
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
            .padding(.top, 6)
        }
        .animation(.spring(duration: 0.3), value: model.showStartOptions)
        .onChange(of: focus) { _, newValue in
            if newValue == nil { model.normalizeTexts() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") { focus = nil }.fontWeight(.semibold)
            }
        }
    }
}

// MARK: - Départ

struct StartRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 12) {
            Circle()
                .fill(Color.accentColor)
                .frame(width: 12, height: 12)
                .padding(4)
                .background(Circle().fill(Color.accentColor.opacity(0.2)))
            VStack(alignment: .leading, spacing: 1) {
                Text("Départ").font(.caption).foregroundStyle(.secondary)
                if model.locating {
                    Text("Recherche de ta position…").font(.body.weight(.semibold))
                } else {
                    Text(model.start?.label ?? "Choisis un point de départ")
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                }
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

struct Chip: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color(uiColor: .tertiarySystemBackground), in: Capsule())
                .overlay(Capsule().stroke(Color(uiColor: .separator), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Objectif

struct TargetCard<Content: View>: View {
    let title: String
    let isAuto: Bool
    var footnote: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if isAuto {
                    Text("auto")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) { content }
            if let footnote, !footnote.isEmpty {
                Text(footnote).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
        .background(isAuto ? Color.clear : Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if isAuto {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(uiColor: .separator), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
    }
}

struct NumberField: View {
    @Environment(AppModel.self) private var model
    let field: InputField
    let placeholder: String
    var focus: FocusState<InputField?>.Binding

    var body: some View {
        TextField(placeholder, text: Binding(get: { model.text(field) }, set: { model.edit(field, $0) }))
            .keyboardType(field.isDecimal ? .decimalPad : .numberPad)
            .focused(focus, equals: field)
            .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(model.computedField == field.group ? Color.secondary : Color.primary)
            .fixedSize()
            .accessibilityLabel(accessibilityName)
    }

    private var accessibilityName: String {
        switch field {
        case .distance: "Distance en kilomètres"
        case .hours: "Heures"
        case .minutes: "Minutes"
        case .paceMin: "Minutes par kilomètre"
        case .paceSec: "Secondes par kilomètre"
        case .speed: "Vitesse en kilomètres par heure"
        }
    }
}

struct UnitLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.trailing, 3)
    }
}
