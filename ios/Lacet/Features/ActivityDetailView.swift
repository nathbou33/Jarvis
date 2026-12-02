import SwiftUI
import MapKit
import Charts

/// Fiche d'une sortie : carte, chiffres, records, allure au kilomètre, ressenti, notes, matériel.
struct ActivityDetailView: View {
    @Environment(AppModel.self) private var model
    let activityID: UUID
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var notes = ""
    @State private var sharing = false
    @State private var confirmDelete = false

    var body: some View {
        if let a = model.activity(activityID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TrackMap(activity: a)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(.title2.weight(.bold))
                        Text("\(a.sport.emoji) \(a.dateText)").font(.subheadline).foregroundStyle(.secondary)
                    }

                    ActivityStatsGrid(activity: a)

                    recordsSection(a)

                    if a.splits.count > 1 {
                        SectionLabel(title: a.sport == .bike ? "Vitesse par tour" : "Allure au kilomètre")
                        SplitsChart(activity: a)
                            .frame(height: 160)
                    }

                    SectionLabel(title: "Ressenti")
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { level in
                            Button {
                                model.update(a.id) { $0.feeling = $0.feeling == level ? nil : level }
                            } label: {
                                Text(Feeling.emojis[level - 1])
                                    .font(.system(size: 28))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                    .background(a.feeling == level ? Theme.accent.opacity(0.18) : Color(uiColor: .secondarySystemBackground),
                                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(a.feeling == level ? Theme.accent : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Feeling.labels[level - 1])
                        }
                    }

                    SectionLabel(title: "Notes")
                    TextField("Comment s’est passée ta sortie ?", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(12)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .onAppear { notes = a.notes ?? "" }
                        .onDisappear { saveNotes() }
                        .onSubmit { saveNotes() }

                    gearSection(a)

                    HStack(spacing: 8) {
                        Button {
                            sharing = true
                        } label: {
                            Label("Partager", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)

                        ShareLink(item: model.gpx(for: a), preview: SharePreview(a.name, image: Image(systemName: a.sport.symbol))) {
                            Label("GPX", systemImage: "doc")
                                .font(.headline)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                    }
                    .controlSize(.large)

                    Button("Supprimer la sortie", role: .destructive) { confirmDelete = true }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
                .padding(16)
            }
            .navigationTitle(a.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Renommer") {
                        newTitle = a.name
                        renaming = true
                    }
                }
            }
            .alert("Renommer la sortie", isPresented: $renaming) {
                TextField("Titre", text: $newTitle)
                Button("Enregistrer") {
                    let t = newTitle.trimmingCharacters(in: .whitespaces)
                    model.update(a.id) { $0.title = t.isEmpty ? nil : t }
                }
                Button("Annuler", role: .cancel) {}
            }
            .confirmationDialog("Supprimer cette sortie ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) { model.delete(a) }
            }
            .sheet(isPresented: $sharing) { ShareSheet(activity: a) }
        } else {
            ContentUnavailableView("Sortie introuvable", systemImage: "questionmark.circle")
        }
    }

    private func saveNotes() {
        let text = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard model.activity(activityID)?.notes ?? "" != text else { return }
        model.update(activityID) { $0.notes = text.isEmpty ? nil : text }
    }

    @ViewBuilder
    private func recordsSection(_ a: Activity) -> some View {
        let efforts = Records.distances(for: a.sport).compactMap { d in (a.efforts?[d.key]).map { (d, $0) } }
        if !efforts.isEmpty {
            let current = model.currentRecords(in: a)
            SectionLabel(title: "Meilleurs temps de la sortie")
            Card {
                ForEach(efforts, id: \.0.key) { d, seconds in
                    HStack {
                        Text(d.label).font(.subheadline.weight(.semibold))
                        if current.contains(d.key) {
                            Label("Record", systemImage: "trophy.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.orange)
                                .labelStyle(.titleAndIcon)
                        }
                        Spacer()
                        Text(Format.clock(seconds)).font(.subheadline.weight(.bold).monospacedDigit())
                        Text(a.sport.usesPace ? "\(Format.pace(seconds / (d.meters / 1000))) /km" : "\(Format.speed(d.meters / 1000 / (seconds / 3600))) km/h")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 76, alignment: .trailing)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func gearSection(_ a: Activity) -> some View {
        let options = model.gear.filter { $0.kind == GearKind.forSport(a.sport) && (!$0.retired || $0.id == a.gearID) }
        if !options.isEmpty {
            SectionLabel(title: "Matériel")
            Menu {
                Button("Aucun") { model.update(a.id) { $0.gearID = nil } }
                ForEach(options) { g in
                    Button(g.name) { model.update(a.id) { $0.gearID = g.id } }
                }
            } label: {
                HStack {
                    Image(systemName: GearKind.forSport(a.sport).symbol).foregroundStyle(Theme.accent)
                    Text(model.gearItem(a.gearID)?.name ?? "Aucun").foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                }
                .padding(12)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }
}

/// Carte d'une sortie : la trace en orange, le parcours prévu en transparence.
struct TrackMap: View {
    let activity: Activity

    var body: some View {
        let coords = activity.points.map(\.coordinate)
        Map(initialPosition: Self.position(for: coords), interactionModes: [.zoom, .pan]) {
            if let route = activity.route, route.count > 1 {
                MapPolyline(coordinates: route.map(\.cl))
                    .stroke(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if coords.count > 1 {
                MapPolyline(coordinates: coords.map(\.cl))
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            if let first = coords.first {
                Annotation("Départ", coordinate: first.cl) {
                    Circle().fill(Color.green).frame(width: 14, height: 14).overlay(Circle().stroke(Color.white, lineWidth: 3))
                }
                .annotationTitles(.hidden)
            }
            if let last = coords.last, coords.count > 1 {
                Annotation("Arrivée", coordinate: last.cl) {
                    Circle().fill(Color.red).frame(width: 14, height: 14).overlay(Circle().stroke(Color.white, lineWidth: 3))
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }

    static func position(for coords: [Coordinate]) -> MapCameraPosition {
        guard let b = Geo.bounds(coords) else { return .automatic }
        let center = CLLocationCoordinate2D(latitude: (b.southWest.lat + b.northEast.lat) / 2, longitude: (b.southWest.lng + b.northEast.lng) / 2)
        let span = MKCoordinateSpan(latitudeDelta: max(0.004, (b.northEast.lat - b.southWest.lat) * 1.35),
                                    longitudeDelta: max(0.004, (b.northEast.lng - b.southWest.lng) * 1.35))
        return .region(MKCoordinateRegion(center: center, span: span))
    }
}

/// Allure (ou vitesse) de chaque tour, en barres.
struct SplitsChart: View {
    let activity: Activity

    var body: some View {
        let km = activity.splitKm
        let values = activity.splits.enumerated().map { i, s -> (Int, Double) in
            (i + 1, activity.sport.usesPace ? s / km / 60 : km / (s / 3600))
        }
        let target = activity.sport.usesPace ? Format.paceFromSpeed(activity.targetSpeedKmh) / 60 : activity.targetSpeedKmh
        Chart {
            ForEach(values, id: \.0) { lap, value in
                BarMark(x: .value("Tour", lap), y: .value(activity.sport.usesPace ? "Allure" : "Vitesse", value))
                    .foregroundStyle(Theme.accent.gradient)
                    .cornerRadius(4)
            }
            RuleMark(y: .value("Objectif", target))
                .foregroundStyle(Color.orange)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .annotation(position: .top, alignment: .trailing) {
                    Text("objectif").font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                }
        }
        .chartYScale(domain: .automatic(includesZero: !activity.sport.usesPace, reversed: activity.sport.usesPace))
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(activity.sport.usesPace ? Format.pace(v * 60) : Format.speed(v))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic) { value in
                AxisValueLabel {
                    if let lap = value.as(Int.self) { Text("\(Int(Double(lap) * km))") }
                }
            }
        }
    }
}
