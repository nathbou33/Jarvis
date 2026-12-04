import SwiftUI
import SwiftData
import Charts
import PhotosUI

struct BodyView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyEntry.date, order: .reverse) private var entries: [BodyEntry]
    @State private var showAdd = false
    @State private var compare = false

    private var photos: [BodyEntry] { entries.filter { $0.photo != nil } }

    private struct Point: Identifiable { let id = UUID(); let date: Date; let value: Double; let series: String }

    private var weightPoints: [Point] {
        entries.compactMap { e in e.weight.map { Point(date: e.date, value: $0, series: "Poids") } }.sorted { $0.date < $1.date }
    }

    private var measurePoints: [Point] {
        var out: [Point] = []
        for e in entries {
            if let v = e.arm { out.append(Point(date: e.date, value: v, series: "Bras")) }
            if let v = e.chest { out.append(Point(date: e.date, value: v, series: "Poitrine")) }
            if let v = e.waist { out.append(Point(date: e.date, value: v, series: "Taille")) }
        }
        return out.sorted { $0.date < $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summary
                Button { showAdd = true } label: { Label("Nouvelle mesure", systemImage: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon)
                if weightPoints.count > 1 { weightChart }
                if measurePoints.count > 1 { measureChart }
                if photos.count >= 2 { beforeAfter }
                if !photos.isEmpty { gallery }
                if entries.isEmpty {
                    EmptyState(symbol: "figure.arms.open", title: "Suis ta transformation",
                               text: "Ajoute ton poids, tes mensurations (bras, poitrine, taille) et une photo toutes les 2 à 4 semaines, toujours dans la même lumière.")
                } else {
                    list
                }
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationTitle("Corps & photos")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAdd) { BodyEntrySheet() }
    }

    private var summary: some View {
        let w = entries.first { $0.weight != nil }?.weight
        let firstW = entries.last { $0.weight != nil }?.weight
        let arm = entries.first { $0.arm != nil }?.arm
        let firstArm = entries.last { $0.arm != nil }?.arm
        return HStack(spacing: 12) {
            StatTile(value: w.map { Fmt.kg($0) } ?? "—", label: delta(w, firstW, unit: "kg") ?? "Poids")
            StatTile(value: arm.map { "\(Fmt.kg($0, unit: false)) cm" } ?? "—", label: delta(arm, firstArm, unit: "cm").map { "Bras " + $0 } ?? "Tour de bras", color: JarvisPalette.gold)
            StatTile(value: "\(photos.count)", label: "Photos", color: JarvisPalette.green)
        }
    }

    private func delta(_ now: Double?, _ first: Double?, unit: String) -> String? {
        guard let now, let first, now != first else { return nil }
        let d = ((now - first) * 10).rounded() / 10
        guard d != 0 else { return nil }
        return (d > 0 ? "+" : "−") + Fmt.kg(abs(d), unit: false) + " " + unit
    }

    private var weightChart: some View {
        Card {
            HUDLabel("Poids de corps")
            Chart(weightPoints) { p in
                LineMark(x: .value("Date", p.date), y: .value("kg", p.value))
                    .foregroundStyle(JarvisPalette.cyan).lineStyle(StrokeStyle(lineWidth: 3)).interpolationMethod(.monotone)
                PointMark(x: .value("Date", p.date), y: .value("kg", p.value)).foregroundStyle(JarvisPalette.cyan)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 160)
            Text("En prise de muscle, vise +0,25 à +0,5 kg par mois : au-delà, c'est surtout du gras.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var measureChart: some View {
        Card(tint: JarvisPalette.gold) {
            HUDLabel("Mensurations (cm)", color: JarvisPalette.gold)
            Chart(measurePoints) { p in
                LineMark(x: .value("Date", p.date), y: .value("cm", p.value))
                    .foregroundStyle(by: .value("Mesure", p.series))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", p.date), y: .value("cm", p.value))
                    .foregroundStyle(by: .value("Mesure", p.series))
            }
            .chartForegroundStyleScale(["Bras": JarvisPalette.gold, "Poitrine": JarvisPalette.cyan, "Taille": JarvisPalette.red])
            .frame(height: 160)
        }
    }

    private var beforeAfter: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Avant / après")
            if let first = photos.last, let last = photos.first,
               let a = first.photo.flatMap(UIImage.init(data:)), let b = last.photo.flatMap(UIImage.init(data:)) {
                CompareSlider(before: a, after: b, beforeLabel: first.date.shortLabel, afterLabel: last.date.shortLabel)
            }
        }
    }

    private var gallery: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Photos", trailing: "\(photos.count)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(photos) { e in
                        if let img = e.photo.flatMap(UIImage.init(data:)) {
                            VStack(spacing: 4) {
                                Image(uiImage: img).resizable().scaledToFill().frame(width: 110, height: 150).clipShape(RoundedRectangle(cornerRadius: 14))
                                Text(e.date.shortLabel).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Mesures")
            ForEach(entries) { e in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.date.dayLabel).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text(describe(e)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if e.photo != nil { Image(systemName: "photo").foregroundStyle(JarvisPalette.green) }
                    Button(role: .destructive) { context.delete(e); try? context.save() } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Supprimer cette mesure")
                }
                .padding(14)
                .glass(cornerRadius: 16)
            }
        }
    }

    private func describe(_ e: BodyEntry) -> String {
        var parts: [String] = []
        if let w = e.weight { parts.append(Fmt.kg(w)) }
        if let v = e.arm { parts.append("bras \(Fmt.kg(v, unit: false))") }
        if let v = e.chest { parts.append("poitrine \(Fmt.kg(v, unit: false))") }
        if let v = e.waist { parts.append("taille \(Fmt.kg(v, unit: false))") }
        return parts.isEmpty ? "Photo" : parts.joined(separator: " · ")
    }
}

/// Drag the handle to reveal the "after" photo over the "before" one.
struct CompareSlider: View {
    let before: UIImage
    let after: UIImage
    let beforeLabel: String
    let afterLabel: String
    @State private var split: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Image(uiImage: before).resizable().scaledToFill().frame(width: w, height: geo.size.height).clipped()
                Image(uiImage: after).resizable().scaledToFill().frame(width: w, height: geo.size.height).clipped()
                    .mask(alignment: .leading) { Rectangle().frame(width: w * split) }
                Rectangle().fill(JarvisPalette.cyan).frame(width: 2).glow().offset(x: w * split - 1)
                Circle().fill(JarvisPalette.cyan).frame(width: 30, height: 30)
                    .overlay(Image(systemName: "arrow.left.and.right").font(.caption.weight(.bold)).foregroundStyle(.black))
                    .offset(x: w * split - 15)
                VStack {
                    HStack {
                        Text(afterLabel).font(.caption2.weight(.bold)).padding(6).background(Capsule().fill(.black.opacity(0.6)))
                        Spacer()
                        Text(beforeLabel).font(.caption2.weight(.bold)).padding(6).background(Capsule().fill(.black.opacity(0.6)))
                    }
                    Spacer()
                }
                .padding(8)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in split = min(1, max(0, v.location.x / w)) })
        }
        .frame(height: 380)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(JarvisPalette.cyan.opacity(0.4)))
        .accessibilityLabel("Comparaison avant après")
    }
}

struct BodyEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @State private var date = Date()
    @State private var weight = ""
    @State private var arm = ""
    @State private var chest = ""
    @State private var waist = ""
    @State private var photo: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    row("Poids", $weight, "kg")
                }
                Section("Mensurations") {
                    row("Tour de bras", $arm, "cm")
                    row("Poitrine", $chest, "cm")
                    row("Taille (nombril)", $waist, "cm")
                }
                Section("Photo de progression") {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 260).frame(maxWidth: .infinity)
                    }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: { Label("Prendre une photo", systemImage: "camera") }
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images) { Label("Choisir dans Photos", systemImage: "photo") }
                    Text("Astuce : même endroit, même lumière, même pose, à jeun le matin.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Nouvelle mesure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer") { save() }.disabled(!canSave) }
            }
            .onChange(of: pickerItem) {
                Task {
                    if let d = try? await pickerItem?.loadTransferable(type: Data.self), let img = UIImage(data: d) { photo = img }
                }
            }
            .fullScreenCover(isPresented: $showCamera) { CameraPicker { photo = $0 }.ignoresSafeArea() }
            .task {
                if weight.isEmpty, profiles.first?.healthEnabled == true, let w = await HealthService.shared.latestBodyMass() {
                    weight = Fmt.kg((w * 10).rounded() / 10, unit: false)
                }
            }
        }
    }

    private var canSave: Bool {
        photo != nil || [weight, arm, chest, waist].contains { Num.double($0) != nil }
    }

    private func row(_ title: String, _ text: Binding<String>, _ unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).mono(17, .bold).frame(width: 90)
            Text(unit).foregroundStyle(.secondary)
        }
    }

    private func save() {
        let jpeg = photo.map { PRPhotoReader.normalized($0, maxSide: 1600) }?.jpegData(compressionQuality: 0.8)
        let e = BodyEntry(date: date, weight: Num.double(weight), waist: Num.double(waist), chest: Num.double(chest), arm: Num.double(arm), photo: jpeg)
        context.insert(e)
        try? context.save()
        if let w = e.weight, profiles.first?.healthEnabled == true {
            Task { await HealthService.shared.saveBodyMass(w, date: date) }
        }
        Haptic.success()
        dismiss()
    }
}
