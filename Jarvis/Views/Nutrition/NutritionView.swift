import SwiftUI
import SwiftData
import Charts
import PhotosUI

struct NutritionView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \NutritionDay.day, order: .reverse) private var days: [NutritionDay]
    @Query private var profiles: [Profile]
    @Query(sort: \BodyEntry.date, order: .reverse) private var bodyEntries: [BodyEntry]
    @State private var showCustom = false
    @State private var showAI = false

    private var targets: NutritionPlan.Targets {
        NutritionPlan.targets(bodyWeight: bodyEntries.first { $0.weight != nil }?.weight, goal: profiles.first?.goal ?? .muscle)
    }

    private var today: NutritionDay? {
        let d = Calendar.current.startOfDay(for: .now)
        return days.first { $0.day == d }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                rings
                quickAdd
                meals
                weekChart
                Text("Objectifs calculés pour \(profiles.first?.goal.label.lowercased() ?? "la prise de muscle") : \(Int(targets.protein)) g de protéines (2 g par kg), \(Int(targets.kcal)) kcal. Ce sont des repères, pas une prescription médicale.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(JarvisBackground())
        .navigationTitle("Nutrition")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCustom) { MealEntrySheet { add($0) } }
        .sheet(isPresented: $showAI) { MealAISheet { add($0) } }
    }

    private var rings: some View {
        let p = today?.protein ?? 0, k = today?.kcal ?? 0, w = today?.water ?? 0
        return HStack(spacing: 14) {
            ring(value: p, goal: targets.protein, unit: "g", label: "Protéines", color: JarvisPalette.cyan)
            ring(value: k, goal: targets.kcal, unit: "kcal", label: "Calories", color: JarvisPalette.gold)
            VStack(spacing: 8) {
                ring(value: w, goal: targets.water, unit: "L", label: "Eau", color: JarvisPalette.blue, small: true)
                Button { addWater(0.5) } label: { Label("0,5 L", systemImage: "drop.fill").font(.caption.weight(.bold)) }
                    .buttonStyle(.bordered).tint(JarvisPalette.blue)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func ring(value: Double, goal: Double, unit: String, label: String, color: Color, small: Bool = false) -> some View {
        let size: CGFloat = small ? 70 : 100
        return VStack(spacing: 6) {
            ZStack {
                Circle().stroke(color.opacity(0.15), lineWidth: small ? 8 : 11)
                Circle().trim(from: 0, to: min(1, goal > 0 ? value / goal : 0))
                    .stroke(color, style: StrokeStyle(lineWidth: small ? 8 : 11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(0.6), radius: 6)
                VStack(spacing: 0) {
                    Text(unit == "L" ? String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",") : "\(Int(value))")
                        .mono(small ? 15 : 20, .bold).foregroundStyle(.white)
                    Text("/ \(unit == "L" ? String(format: "%.1f", goal).replacingOccurrences(of: ".", with: ",") : "\(Int(goal))") \(unit)")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .frame(width: size, height: size)
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(color)
        }
    }

    private var quickAdd: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Ajout rapide")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(NutritionPlan.quickFoods) { f in
                        Button {
                            add(Meal(time: .now, name: f.name, protein: f.protein, kcal: f.kcal))
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: f.symbol).font(.title3).foregroundStyle(JarvisPalette.cyan)
                                Text(f.name).font(.caption2.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                                Text("\(Int(f.protein)) g · \(Int(f.kcal))").font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            .frame(width: 92, height: 92)
                            .glass(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 12) {
                Button { showAI = true } label: { Label("Repas par photo / texte", systemImage: "sparkles").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.green))
                Button { showCustom = true } label: { Label("Manuel", systemImage: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
            }
        }
    }

    @ViewBuilder private var meals: some View {
        if let t = today, !t.meals.isEmpty {
            Card {
                HUDLabel("Aujourd'hui")
                ForEach(t.meals.sorted { $0.time > $1.time }) { m in
                    HStack {
                        Text(m.time.formatted(date: .omitted, time: .shortened)).mono(12).foregroundStyle(.secondary).frame(width: 46, alignment: .leading)
                        Text(m.name).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        Text("\(Int(m.protein)) g").mono(13, .bold).foregroundStyle(JarvisPalette.cyan)
                        Text("\(Int(m.kcal))").mono(13).foregroundStyle(JarvisPalette.gold).frame(width: 44, alignment: .trailing)
                        Button { remove(m) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Retirer \(m.name)")
                    }
                }
            }
        }
    }

    private struct DayPoint: Identifiable { let id = UUID(); let day: Date; let protein: Double }

    @ViewBuilder private var weekChart: some View {
        let points: [DayPoint] = (0..<7).reversed().compactMap { i in
            guard let d = Calendar.current.date(byAdding: .day, value: -i, to: Calendar.current.startOfDay(for: .now)) else { return nil }
            return DayPoint(day: d, protein: days.first { $0.day == d }?.protein ?? 0)
        }
        if points.contains(where: { $0.protein > 0 }) {
            Card {
                HUDLabel("Protéines sur 7 jours")
                Chart {
                    ForEach(points) { p in
                        BarMark(x: .value("Jour", p.day, unit: .day), y: .value("g", p.protein))
                            .foregroundStyle(p.protein >= targets.protein * 0.95 ? JarvisPalette.green : JarvisPalette.cyan)
                            .cornerRadius(4)
                    }
                    RuleMark(y: .value("Objectif", targets.protein))
                        .foregroundStyle(JarvisPalette.gold)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                .frame(height: 150)
            }
        }
    }

    // MARK: Data

    private func todayEntry() -> NutritionDay {
        if let t = today { return t }
        let t = NutritionDay(day: .now)
        context.insert(t)
        return t
    }

    private func add(_ meal: Meal) {
        let t = todayEntry()
        t.meals.append(meal)
        try? context.save()
        Haptic.tap()
    }

    private func remove(_ meal: Meal) {
        guard let t = today else { return }
        t.meals.removeAll { $0.id == meal.id }
        try? context.save()
    }

    private func addWater(_ liters: Double) {
        let t = todayEntry()
        t.water += liters
        try? context.save()
        Haptic.tap()
    }
}

struct MealEntrySheet: View {
    let onAdd: (Meal) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var protein = ""
    @State private var kcal = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Repas (ex. pâtes bolo)", text: $name)
                HStack { Text("Protéines"); Spacer(); TextField("g", text: $protein).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80); Text("g").foregroundStyle(.secondary) }
                HStack { Text("Calories"); Spacer(); TextField("kcal", text: $kcal).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 80); Text("kcal").foregroundStyle(.secondary) }
            }
            .scrollContentBackground(.hidden)
            .background(JarvisBackground())
            .navigationTitle("Ajouter un repas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        onAdd(Meal(time: .now, name: name.isEmpty ? "Repas" : name, protein: Num.double(protein) ?? 0, kcal: Num.double(kcal) ?? 0))
                        dismiss()
                    }
                    .disabled(Num.double(protein) == nil && Num.double(kcal) == nil)
                }
            }
        }
    }
}

/// Describe or photograph a meal: Claude estimates protein and calories.
struct MealAISheet: View {
    let onAdd: (Meal) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var image: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var busy = false
    @State private var result: ClaudeClient.MealEstimate?
    @State private var error: String?
    private let hasKey = Keychain.apiKey != nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !hasKey {
                        Label("Ajoute ta clé API Claude dans Réglages pour cette fonction.", systemImage: "key.fill").foregroundStyle(JarvisPalette.gold)
                    }
                    TextField("Ex. : 200 g de riz, 150 g de poulet, sauce curry", text: $text, axis: .vertical)
                        .lineLimit(2...5)
                        .padding(14)
                        .glass(cornerRadius: 14)
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    HStack(spacing: 12) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { Label("Photo", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images) { Label("Galerie", systemImage: "photo").frame(maxWidth: .infinity) }
                            .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
                    }
                    Button { Task { await estimate() } } label: {
                        HStack { if busy { ProgressView().tint(.black) }; Text(busy ? "Jarvis calcule…" : "Estimer") }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.neon(JarvisPalette.green))
                    .disabled(!hasKey || busy || (text.isEmpty && image == nil))
                    if let error { Text(error).font(.footnote).foregroundStyle(JarvisPalette.red) }
                    if let r = result {
                        Card(tint: JarvisPalette.green) {
                            Text(r.name).font(.headline).foregroundStyle(.white)
                            HStack(spacing: 12) {
                                StatTile(value: "\(Int(r.protein_g)) g", label: "Protéines")
                                StatTile(value: "\(Int(r.kcal))", label: "kcal", color: JarvisPalette.gold)
                            }
                            Button("Ajouter à aujourd'hui") {
                                onAdd(Meal(time: .now, name: r.name, protein: r.protein_g, kcal: r.kcal))
                                dismiss()
                            }
                            .buttonStyle(.neon(JarvisPalette.green))
                        }
                    }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("Repas par IA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .onChange(of: pickerItem) {
                Task {
                    if let d = try? await pickerItem?.loadTransferable(type: Data.self), let img = UIImage(data: d) { image = img }
                }
            }
            .fullScreenCover(isPresented: $showCamera) { CameraPicker { image = $0 }.ignoresSafeArea() }
        }
    }

    private func estimate() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            result = try await ClaudeClient().estimateMeal(text: text, jpeg: image.flatMap { PRPhotoReader.jpegForAI($0) })
        } catch {
            self.error = error.localizedDescription
        }
    }
}
