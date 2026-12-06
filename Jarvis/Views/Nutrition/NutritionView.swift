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
                Button { showAI = true } label: { Label("Repas en photo", systemImage: "camera.fill").frame(maxWidth: .infinity) }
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

/// Photo of the meal → foods recognised on the iPhone (no key needed), portions in one tap, then added.
/// With an API key, Claude's estimate of the whole plate is shown on top.
struct MealAISheet: View {
    let onAdd: (Meal) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var analysing = false
    @State private var looksLikeFood = true
    /// Chosen foods and their number of portions.
    @State private var items: [(food: FoodDB.Food, portions: Double)] = []
    @State private var search = ""
    @State private var showSearch = false
    @State private var ai: ClaudeClient.MealEstimate?
    @State private var aiBusy = false
    @State private var aiError: String?
    @State private var openedCamera = false
    private let hasKey = Keychain.apiKey != nil
    private let cameraAvailable = UIImagePickerController.isSourceTypeAvailable(.camera)

    private var protein: Double { items.reduce(0) { $0 + $1.food.protein * $1.portions } }
    private var kcal: Double { items.reduce(0) { $0 + $1.food.kcal * $1.portions } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    photoArea
                    if let ai { aiCard(ai) }
                    if aiBusy {
                        Label("Analyse précise par l'IA…", systemImage: "sparkles").font(.caption).foregroundStyle(.secondary)
                    }
                    if let aiError { Text(aiError).font(.caption).foregroundStyle(JarvisPalette.red) }
                    if image != nil && !analysing { foundSection }
                    addFoodSection
                    if !items.isEmpty { totalCard }
                }
                .padding(20)
            }
            .background(JarvisBackground())
            .navigationTitle("Ajouter un repas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .onAppear {
                // Straight to the camera: one photo is enough.
                if cameraAvailable && !openedCamera && image == nil { openedCamera = true; showCamera = true }
            }
            .onChange(of: pickerItem) {
                Task {
                    if let d = try? await pickerItem?.loadTransferable(type: Data.self), let img = UIImage(data: d) { await analyse(img) }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in Task { await analyse(img) } }.ignoresSafeArea()
            }
        }
    }

    // MARK: Sections

    private var photoArea: some View {
        VStack(spacing: 12) {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay {
                        if analysing {
                            RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.5))
                            VStack(spacing: 8) { ProgressView().tint(.white); Text("Titan regarde ton assiette…").font(.subheadline.weight(.semibold)) }
                                .foregroundStyle(.white)
                        }
                    }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "camera.viewfinder").font(.system(size: 44)).foregroundStyle(JarvisPalette.cyan).glow()
                    Text("Prends ton assiette en photo").font(.headline).foregroundStyle(.white)
                    Text("Titan reconnaît le plat et calcule protéines et calories. Tu ajustes la portion d'un geste.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 18)
            }
            HStack(spacing: 12) {
                if cameraAvailable {
                    Button { showCamera = true } label: { Label(image == nil ? "Photo" : "Reprendre", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.neon(JarvisPalette.cyan))
                }
                PhotosPicker(selection: $pickerItem, matching: .images) { Label("Galerie", systemImage: "photo").frame(maxWidth: .infinity) }
                    .buttonStyle(.neon(JarvisPalette.cyan, filled: false))
            }
        }
    }

    @ViewBuilder private var foundSection: some View {
        if items.isEmpty {
            Card(tint: JarvisPalette.gold) {
                Text(looksLikeFood ? "Je vois un plat mais je ne sais pas lequel. C'est un de ceux-là ?" : "Je ne reconnais pas de nourriture sur cette photo. Choisis ton plat :")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                    ForEach(FoodDB.suggestions.compactMap(FoodDB.food), id: \.id) { f in
                        Button { add(f) } label: {
                            Text(f.name).font(.caption.weight(.semibold)).foregroundStyle(.white).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading).padding(.horizontal, 10)
                                .glass(cornerRadius: 12)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            HUDLabel("Dans ton assiette")
            ForEach(Array(items.enumerated()), id: \.element.food.id) { i, item in
                foodRow(i, item)
            }
            Text("Touche ½, 1, 1½ ou 2 pour la quantité. Retire ce qui n'y est pas avec ✕.").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func foodRow(_ i: Int, _ item: (food: FoodDB.Food, portions: Double)) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: item.food.symbol).foregroundStyle(JarvisPalette.cyan).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.food.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Text("1 portion = \(item.food.portion)").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Int(item.food.protein * item.portions)) g").mono(14, .bold).foregroundStyle(JarvisPalette.cyan)
                Text("\(Int(item.food.kcal * item.portions))").mono(14).foregroundStyle(JarvisPalette.gold).frame(width: 44, alignment: .trailing)
                Button { items.remove(at: i) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.borderless).accessibilityLabel("Retirer \(item.food.name)")
            }
            HStack(spacing: 6) {
                ForEach([0.5, 1, 1.5, 2], id: \.self) { p in
                    Button {
                        items[i].portions = p
                        Haptic.tap()
                    } label: {
                        Text(p == 0.5 ? "½" : p == 1.5 ? "1½" : "\(Int(p))")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .foregroundStyle(item.portions == p ? Color.black : JarvisPalette.cyan)
                            .background(Capsule().fill(item.portions == p ? JarvisPalette.cyan : JarvisPalette.cyan.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .glass(cornerRadius: 14)
    }

    private var addFoodSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation { showSearch.toggle() } } label: {
                Label(items.isEmpty && image == nil ? "Ou choisis dans la liste" : "Ajouter un aliment", systemImage: showSearch ? "chevron.up" : "plus.circle")
                    .font(.subheadline.weight(.semibold))
            }
            if showSearch {
                TextField("Rechercher (poulet, pâtes, kebab…)", text: $search)
                    .padding(12).glass(cornerRadius: 12)
                ForEach(FoodDB.search(search).prefix(12)) { f in
                    Button { add(f); search = "" } label: {
                        HStack {
                            Image(systemName: f.symbol).foregroundStyle(JarvisPalette.cyan).frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(f.name).foregroundStyle(.white)
                                Text(f.portion).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(Int(f.protein)) g · \(Int(f.kcal)) kcal").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var totalCard: some View {
        Card(tint: JarvisPalette.green) {
            HStack(spacing: 12) {
                StatTile(value: "\(Int(protein)) g", label: "Protéines")
                StatTile(value: "\(Int(kcal))", label: "kcal", color: JarvisPalette.gold)
            }
            Button("Ajouter à aujourd'hui") {
                let name = items.map { $0.portions == 1 ? $0.food.name : "\($0.food.name) ×\(Fmt.kg($0.portions, unit: false))" }.joined(separator: ", ")
                onAdd(Meal(time: .now, name: name, protein: protein.rounded(), kcal: kcal.rounded()))
                dismiss()
            }
            .buttonStyle(.neon(JarvisPalette.green))
        }
    }

    private func aiCard(_ r: ClaudeClient.MealEstimate) -> some View {
        Card(tint: JarvisPalette.gold) {
            HUDLabel("Estimation précise (IA)", color: JarvisPalette.gold)
            Text(r.name).font(.headline).foregroundStyle(.white)
            HStack(spacing: 12) {
                StatTile(value: "\(Int(r.protein_g)) g", label: "Protéines")
                StatTile(value: "\(Int(r.kcal))", label: "kcal", color: JarvisPalette.gold)
            }
            Button("Ajouter cette estimation") {
                onAdd(Meal(time: .now, name: r.name, protein: r.protein_g.rounded(), kcal: r.kcal.rounded()))
                dismiss()
            }
            .buttonStyle(.neon(JarvisPalette.gold))
        }
    }

    // MARK: Actions

    private func add(_ f: FoodDB.Food) {
        if let i = items.firstIndex(where: { $0.food.id == f.id }) { items[i].portions += 1 } else { items.append((f, 1)) }
        Haptic.tap()
    }

    private func analyse(_ img: UIImage) async {
        image = img
        analysing = true
        ai = nil
        aiError = nil
        let r = await FoodRecognizer.recognize(img)
        items = r.foods.map { ($0, 1) }
        looksLikeFood = r.looksLikeFood
        analysing = false
        if hasKey {
            aiBusy = true
            defer { aiBusy = false }
            do {
                ai = try await ClaudeClient().estimateMeal(text: "", jpeg: PRPhotoReader.jpegForAI(img))
            } catch {
                aiError = "Analyse IA impossible (\(error.localizedDescription)). L'estimation de Titan ci-dessous reste valable."
            }
        }
    }
}
