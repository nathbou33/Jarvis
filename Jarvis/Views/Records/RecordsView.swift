import SwiftUI
import SwiftData
import Charts

struct RecordsView: View {
    @Query(sort: \PersonalRecord.date, order: .reverse) private var records: [PersonalRecord]
    @Query private var sessions: [WorkoutSession]
    @State private var showManual = false
    @State private var showImport = false

    private struct Row: Identifiable {
        let id: String
        let name: String
        let oneRM: Double
        let best: PersonalRecord?
    }

    private var rows: [Row] {
        var ids = Set(records.map(\.exerciseID))
        for s in sessions { for e in s.entries { ids.insert(e.exerciseID) } }
        return ids.compactMap { id -> Row? in
            guard let orm = Brain.currentOneRM(id, sessions: sessions, records: records) else { return nil }
            let name = ExerciseLibrary.def(id)?.name ?? records.first { $0.exerciseID == id }?.exerciseName ?? id
            let best = records.filter { $0.exerciseID == id }.max { $0.oneRM < $1.oneRM }
            return Row(id: id, name: name, oneRM: orm, best: best)
        }
        .sorted { $0.oneRM > $1.oneRM }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Records").hud(32, .heavy).foregroundStyle(.white)
                    HStack(spacing: 12) {
                        Button { showImport = true } label: { Label("Photo", systemImage: "camera.viewfinder").frame(maxWidth: .infinity) }
                            .buttonStyle(.neon(JarvisPalette.gold))
                        Button { showManual = true } label: { Label("Saisir", systemImage: "plus").frame(maxWidth: .infinity) }
                            .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                    }
                    if rows.isEmpty {
                        EmptyState(symbol: "trophy", title: "Aucun record",
                                   text: "Prends en photo tes PR (carnet, tableau, capture d'écran) ou entre-les à la main : Jarvis calcule ton 1RM et toutes tes charges.")
                    } else {
                        ForEach(rows) { r in
                            NavigationLink {
                                RecordDetailView(exerciseID: r.id)
                            } label: {
                                HStack(spacing: 14) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(r.name).font(.headline).foregroundStyle(.white).multilineTextAlignment(.leading)
                                        if let b = r.best {
                                            Text("PR \(Fmt.kg(b.weight)) × \(b.reps) · \(b.date.shortLabel)").font(.caption).foregroundStyle(.secondary)
                                        } else {
                                            Text("D'après tes séances").font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 0) {
                                        Text(Fmt.kg(r.oneRM.rounded(), unit: false)).mono(26, .bold).foregroundStyle(JarvisPalette.gold)
                                        Text("1RM kg").font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }
                                .padding(16)
                                .glass(cornerRadius: 18, tint: JarvisPalette.gold)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .sheet(isPresented: $showManual) { ManualRecordSheet() }
            .sheet(isPresented: $showImport) { PhotoImportView() }
        }
    }
}

// MARK: - Detail

struct RecordDetailView: View {
    let exerciseID: String
    @Environment(\.modelContext) private var context
    @Query(sort: \PersonalRecord.date, order: .reverse) private var allRecords: [PersonalRecord]
    @Query private var sessions: [WorkoutSession]
    @State private var showPercent = false
    @State private var showManual = false

    private var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }
    private var records: [PersonalRecord] { allRecords.filter { $0.exerciseID == exerciseID } }
    private var oneRM: Double { Brain.currentOneRM(exerciseID, sessions: sessions, records: allRecords) ?? 0 }

    private struct Point: Identifiable { let id = UUID(); let date: Date; let value: Double }

    private var points: [Point] {
        var p = records.map { Point(date: $0.date, value: $0.oneRM) }
        for h in Brain.history(exerciseID, sessions: sessions) { p.append(Point(date: h.date, value: h.sets.map(\.oneRM).max() ?? 0)) }
        return p.filter { $0.value > 0 }.sorted { $0.date < $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    HUDLabel("1RM estimé", color: JarvisPalette.gold)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.kg(oneRM.rounded(), unit: false)).mono(64, .heavy).foregroundStyle(.white).glow(JarvisPalette.gold, radius: 14)
                        Text("kg").font(.title2).foregroundStyle(.secondary)
                    }
                    if let d = def { Text(d.cue).font(.footnote).foregroundStyle(.secondary) }
                }

                if points.count > 1 {
                    Card {
                        HUDLabel("Évolution")
                        Chart(points) { p in
                            AreaMark(x: .value("Date", p.date), y: .value("1RM", p.value))
                                .foregroundStyle(LinearGradient(colors: [JarvisPalette.gold.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(.monotone)
                            LineMark(x: .value("Date", p.date), y: .value("1RM", p.value))
                                .foregroundStyle(JarvisPalette.gold)
                                .lineStyle(StrokeStyle(lineWidth: 3))
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Date", p.date), y: .value("1RM", p.value)).foregroundStyle(JarvisPalette.gold)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 180)
                    }
                }

                Button { showPercent = true } label: { Label("Générer des séries en %", systemImage: "percent").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.gold))
                if let best = records.max(by: { $0.oneRM < $1.oneRM }) {
                    ShareCardButton("Partager mon record") {
                        PRShareCard(exercise: def?.name ?? best.exerciseName, weight: best.weight, reps: best.reps, oneRM: best.oneRM, date: best.date)
                    }
                }

                Card {
                    HUDLabel("Tes charges pour N répétitions")
                    let reps = [1, 2, 3, 5, 6, 8, 10, 12, 15]
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                        ForEach(reps, id: \.self) { r in
                            VStack(spacing: 2) {
                                Text(Fmt.kg(Strength.round(Strength.repMax(oneRM: oneRM, reps: r), to: def?.increment ?? 2.5))).mono(16, .bold).foregroundStyle(.white)
                                Text("\(r) RM").font(.caption2).foregroundStyle(JarvisPalette.cyan)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
                        }
                    }
                }

                Card(tint: JarvisPalette.gold) {
                    HStack {
                        HUDLabel("Historique des PR", color: JarvisPalette.gold)
                        Spacer()
                        Button { showManual = true } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                            .accessibilityLabel("Ajouter un record")
                    }
                    if records.isEmpty {
                        Text("Aucun PR saisi : le 1RM vient de tes séances.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(records) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Fmt.kg(r.weight)) × \(r.reps)").mono(16, .bold).foregroundStyle(.white)
                                Text("\(r.date.dayLabel) · \(r.source.label)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("1RM \(Fmt.kg(r.oneRM.rounded()))").font(.caption).foregroundStyle(JarvisPalette.gold)
                            Button(role: .destructive) { context.delete(r) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Supprimer ce record")
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationTitle(def?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPercent) { PercentSheet(exerciseID: exerciseID, onApply: nil) }
        .sheet(isPresented: $showManual) { ManualRecordSheet(exerciseID: exerciseID) }
    }
}

// MARK: - Manual entry

struct ManualRecordSheet: View {
    var exerciseID: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var selected: ExerciseDef?
    @State private var weight = ""
    @State private var reps = "1"
    @State private var date = Date()
    @State private var showPicker = false

    private var oneRM: Double? {
        guard let w = Num.double(weight), let r = Int(reps), r > 0 else { return nil }
        return Strength.oneRM(weight: w, reps: r)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Exercice") {
                    Button { showPicker = true } label: {
                        HStack {
                            Text(selected?.name ?? "Choisir…").foregroundStyle(selected == nil ? JarvisPalette.cyan : .white)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Performance") {
                    HStack {
                        Text("Charge")
                        Spacer()
                        TextField("kg", text: $weight).keyboardType(.decimalPad).multilineTextAlignment(.trailing).mono(18, .bold)
                        Text("kg").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Répétitions")
                        Spacer()
                        TextField("1", text: $reps).keyboardType(.numberPad).multilineTextAlignment(.trailing).mono(18, .bold)
                    }
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                }
                if let orm = oneRM {
                    Section("Calculé par Jarvis") {
                        HStack { Text("1RM estimé"); Spacer(); Text(Fmt.kg(orm.rounded())).mono(17, .bold).foregroundStyle(JarvisPalette.gold) }
                        HStack { Text("Séries à 65 %"); Spacer(); Text("4 × \(Strength.prescribedReps(atPercent: 0.65)) à \(Fmt.kg(Strength.round(orm * 0.65, to: selected?.increment ?? 2.5)))").mono(15) }
                        HStack { Text("Charge pour 8 reps"); Spacer(); Text(Fmt.kg(Strength.round(Strength.repMax(oneRM: orm, reps: 8), to: 2.5))).mono(15) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Nouveau record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }.disabled(selected == nil || oneRM == nil)
                }
            }
            .sheet(isPresented: $showPicker) { ExercisePicker { selected = $0 } }
            .onAppear { if selected == nil, let id = exerciseID { selected = ExerciseLibrary.def(id) } }
        }
    }

    private func save() {
        guard let e = selected, let w = Num.double(weight), let r = Int(reps), r > 0 else { return }
        context.insert(PersonalRecord(exerciseID: e.id, exerciseName: e.name, weight: w, reps: r, date: date, source: .manual))
        try? context.save()
        Haptic.success()
        dismiss()
    }
}
