import SwiftUI
import Charts

/// Onglet Progrès : objectif de la semaine, courbes, totaux, records, badges, matériel.
struct StatsTab: View {
    @Environment(AppModel.self) private var model
    @State private var filter: Sport? = nil
    @State private var selectedBadge: Badge?
    @State private var editingGear: Gear?
    @State private var addingGear = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Sport", selection: $filter) {
                        Text("Tout").tag(Sport?.none)
                        ForEach(Sport.allCases) { s in Text(s.label).tag(Sport?.some(s)) }
                    }
                    .pickerStyle(.segmented)

                    WeekGoalCard(filter: filter)

                    distanceChart

                    if filter == nil || filter == .run, Stats.paceTrend(model.activities, sport: .run).count >= 2 {
                        paceChart
                    }

                    totalsSection

                    recordsSection

                    badgesSection

                    gearSection

                    if !model.activities.isEmpty {
                        NavigationLink {
                            TracesMapView()
                        } label: {
                            Label("Voir toutes mes traces sur la carte", systemImage: "map.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Progrès")
            .sheet(item: $selectedBadge) { badge in
                BadgeDetail(badge: badge)
                    .presentationDetents([.height(320)])
            }
            .sheet(item: $editingGear) { g in
                GearEditor(gear: g, isNew: false)
            }
            .sheet(isPresented: $addingGear) {
                GearEditor(gear: Gear(name: "", kind: filter == .bike ? .bike : .shoes), isNew: true)
            }
        }
    }

    // MARK: Distance par semaine

    private var distanceChart: some View {
        let weeks = model.weeks(sport: filter)
        let goal = model.settings.weeklyGoalKm
        return Card {
            HStack {
                Text("Distance par semaine").font(.headline)
                Spacer()
                Text("12 semaines").font(.caption).foregroundStyle(.secondary)
            }
            Chart {
                ForEach(weeks) { w in
                    BarMark(x: .value("Semaine", w.start, unit: .weekOfYear), y: .value("km", w.distance / 1000))
                        .foregroundStyle(w.distance / 1000 >= goal && filter == nil ? AnyShapeStyle(Color.orange.gradient) : AnyShapeStyle(Theme.accent.gradient))
                        .cornerRadius(4)
                }
                if filter == nil {
                    RuleMark(y: .value("Objectif", goal))
                        .foregroundStyle(Color.orange)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("objectif \(Int(goal)) km").font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                        }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated), centered: false)
                }
            }
            .frame(height: 170)
        }
    }

    // MARK: Allure

    private var paceChart: some View {
        let points = Stats.paceTrend(model.activities, sport: .run)
        let first = points.first?.pace ?? 0, last = points.last?.pace ?? 0
        return Card {
            HStack {
                Text("Allure moyenne en course").font(.headline)
                Spacer()
                if first > 0, last > 0, abs(first - last) >= 1 {
                    Label("\(Format.gap(abs(first - last))) /km", systemImage: last < first ? "arrow.down.right" : "arrow.up.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(last < first ? Color.green : Color.orange)
                }
            }
            Chart {
                ForEach(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value("Allure", p.pace / 60))
                        .foregroundStyle(Theme.accent)
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Date", p.date), y: .value("Allure", p.pace / 60))
                        .foregroundStyle(Theme.accent)
                        .symbolSize(30)
                }
            }
            .chartYScale(domain: .automatic(includesZero: false, reversed: true))
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(Format.pace(v * 60)) } }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 160)
            Text("Plus la courbe monte, plus tu vas vite.").font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Totaux

    private var totalsSection: some View {
        let rows: [(String, Date?)] = [("Ce mois-ci", model.startOfMonth), ("Cette année", model.startOfYear), ("Depuis le début", nil)]
        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Totaux")
            ForEach(rows, id: \.0) { title, since in
                let t = model.totals(sport: filter, since: since)
                HStack {
                    Text(title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Format.distance(t.distance, digits: 1)) · \(t.count) sortie\(t.count > 1 ? "s" : "") · \(Format.duration(t.duration))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    // MARK: Records

    private var recordsSection: some View {
        let sport = filter ?? .run
        let records = Records.personal(model.activities, sport: sport)
        let longest = Records.longest(model.activities, sport: sport)
        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Records · \(sport.label)")
            if records.isEmpty && longest == nil {
                Text("Tes meilleurs temps sur \(Records.distances(for: sport).map(\.label).prefix(3).joined(separator: ", "))… s’afficheront ici après tes premières sorties.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(records) { r in
                    Button {
                        model.openDetail(r.activityID)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(r.label, systemImage: "trophy.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.orange)
                            Text(Format.clock(r.seconds))
                                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.primary)
                            Text(sport.usesPace
                                 ? "\(Format.pace(r.seconds / (r.meters / 1000))) /km · \(r.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))"
                                 : "\(Format.speed(r.meters / 1000 / (r.seconds / 3600))) km/h · \(r.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                if let longest {
                    Button {
                        model.openDetail(longest.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Plus longue", systemImage: "arrow.left.and.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.accent)
                            Text(Format.distance(longest.distance, digits: 1))
                                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.primary)
                            Text(longest.shortDateText).font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Badges

    private var badgesSection: some View {
        let badges = model.badges
        let unlocked = badges.filter(\.isUnlocked).count
        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Badges", help: "\(unlocked) / \(badges.count)")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 12) {
                ForEach(badges) { b in
                    Button {
                        selectedBadge = b
                    } label: {
                        VStack(spacing: 4) {
                            BadgeMedal(badge: b, size: 56)
                            Text(b.title)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(b.isUnlocked ? Color.primary : Color.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(height: 28, alignment: .top)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Matériel

    private var gearSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(title: "Matériel")
                Spacer()
                Button {
                    addingGear = true
                } label: {
                    Label("Ajouter", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
                }
            }
            if model.gear.isEmpty {
                Text("Ajoute tes chaussures ou ton vélo : Lacet compte leurs kilomètres et te prévient quand il est temps de les changer.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(model.gear) { g in
                Button {
                    editingGear = g
                } label: {
                    GearRow(gear: g, kilometers: g.kilometers(in: model.activities))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Objectif de la semaine

struct WeekGoalCard: View {
    @Environment(AppModel.self) private var model
    let filter: Sport?

    var body: some View {
        let week = model.weeks(sport: filter, count: 1).last
        let km = (week?.distance ?? 0) / 1000
        let goal = model.settings.weeklyGoalKm
        let streak = model.weekStreak
        Card {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Theme.accent.opacity(0.15), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: min(1, km / max(goal, 1)))
                        .stroke(km >= goal ? AnyShapeStyle(Color.orange) : AnyShapeStyle(Theme.accent), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(Format.decimal(km, km < 100 ? 1 : 0))
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                        Text("/ \(Int(goal)) km").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 104, height: 104)
                .animation(.spring(duration: 0.6), value: km)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Cette semaine").font(.headline)
                    Text("\(week?.count ?? 0) sortie\((week?.count ?? 0) > 1 ? "s" : "") · \(Format.duration(week?.duration ?? 0))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if streak > 0 {
                        Label("\(streak) semaine\(streak > 1 ? "s" : "") d’affilée", systemImage: "flame.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    HStack(spacing: 8) {
                        Text("Objectif").font(.caption).foregroundStyle(.secondary)
                        Button { model.setWeeklyGoal(goal - 5) } label: { Image(systemName: "minus.circle.fill") }
                            .accessibilityLabel("Baisser l’objectif")
                        Text("\(Int(goal)) km").font(.caption.weight(.bold).monospacedDigit())
                        Button { model.setWeeklyGoal(goal + 5) } label: { Image(systemName: "plus.circle.fill") }
                            .accessibilityLabel("Augmenter l’objectif")
                    }
                    .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct BadgeDetail: View {
    let badge: Badge

    var body: some View {
        VStack(spacing: 12) {
            BadgeMedal(badge: badge, size: 96)
                .padding(.top, 24)
            Text(badge.title).font(.title2.weight(.bold))
            Text(badge.detail).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let date = badge.unlockedAt {
                Label("Débloqué le \(date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR"))))", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                ProgressView(value: badge.progress).tint(Theme.accent).padding(.horizontal, 40)
                Text(badge.progressText).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
    }
}
