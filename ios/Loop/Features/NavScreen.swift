import SwiftUI
import MapKit

/// La sortie en direct, comme un vrai GPS : carte 3D plein écran qui tourne dans le sens de la marche,
/// prochain virage en grand en haut, arrivée et kilomètres restants en bas.
struct NavigationScreen: View {
    @Environment(AppModel.self) private var model
    @State private var follow = true
    @State private var overview = false
    @State private var confirmStop = false
    @State private var confirmHome = false
    @State private var showSOS = false
    @State private var showOptions = false

    var body: some View {
        ZStack(alignment: .top) {
            NavMap(follow: $follow, overview: $overview)
                .ignoresSafeArea()

            VStack(spacing: 8) {
                VStack(spacing: 8) {
                    NavTopBanner()
                    if model.workoutPosition != nil { WorkoutStrip() }
                    HStack(alignment: .top) {
                        Spacer()
                        VStack(spacing: 10) {
                            NavCircleButton(symbol: model.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                                            label: model.voiceEnabled ? "Couper la voix" : "Activer la voix",
                                            tint: model.voiceEnabled ? nil : .secondary) { model.voiceEnabled.toggle() }
                            NavCircleButton(symbol: overview ? "location.north.line.fill" : "map.fill",
                                            label: overview ? "Revenir au guidage" : "Voir tout le parcours") {
                                overview.toggle()
                                follow = !overview
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)

                Spacer(minLength: 0)

                HStack(alignment: .bottom) {
                    PaceBubble()
                    Spacer()
                    if !follow {
                        Button {
                            overview = false
                            follow = true
                        } label: {
                            Label("Recentrer", systemImage: "location.north.line.fill")
                                .font(.headline)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .background(Color(uiColor: .systemBackground), in: Capsule())
                                .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 12)
                .animation(.snappy, value: follow)

                NavBottomCard(confirmStop: $confirmStop, confirmHome: $confirmHome, showSOS: $showSOS, showOptions: $showOptions)
            }
            .padding(.top, 4)
        }
        .confirmationDialog("Terminer l’activité ?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Terminer et enregistrer") { model.finishLive() }
            Button("Continuer", role: .cancel) {}
        }
        .confirmationDialog("Rentrer au départ par le plus court ?", isPresented: $confirmHome, titleVisibility: .visible) {
            Button("Me ramener au départ") { model.returnHome() }
            Button("Continuer le parcours", role: .cancel) {}
        }
        .confirmationDialog("Sécurité", isPresented: $showSOS, titleVisibility: .visible) {
            if model.hasSafetyContact {
                Button("Envoyer ma position à \(model.settings.safetyName.isEmpty ? "mon proche" : model.settings.safetyName)") { model.sendSOS() }
            } else {
                Button("Choisir un proche à prévenir") { showOptions = true }
            }
            Button("Appeler les secours (112)", role: .destructive) { model.callEmergency() }
            Button("Annuler", role: .cancel) {}
        }
        .sheet(isPresented: $showOptions) {
            RunOptionsView()
                .presentationDetents([.large])
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.turnPulse)
        .sensoryFeedback(.warning, trigger: model.stepPulse)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.splitCount)
    }
}

// MARK: - Carte

/// Carte de navigation : caméra inclinée qui suit le coureur, tracé à venir en couleur,
/// tracé fait en gris, flèche du prochain virage, fantôme et arrivée.
struct NavMap: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Binding var follow: Bool
    @Binding var overview: Bool
    @State private var position: MapCameraPosition = .automatic
    @State private var cameraHeading = 0.0
    /// Où apparaît le coureur à l'écran quand la caméra le suit (fixe : c'est la carte qui défile).
    @State private var puck: CGPoint?
    /// Décalage de la caméra vers l'avant (part de sa distance), calé pour que le coureur
    /// apparaisse aux deux tiers de la hauteur de l'écran, comme dans Waze.
    @State private var lookAhead = 0.12
    @State private var calibrations = 0
    @State private var mapSize: CGSize = .zero

    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                let behind = model.navBehind
                if behind.count > 1 {
                    MapPolyline(coordinates: behind.map(\.cl))
                        .stroke(Color(uiColor: .systemGray2), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                }
                let ahead = model.navAhead
                if ahead.count > 1 {
                    MapPolyline(coordinates: ahead.map(\.cl))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: ahead.map(\.cl))
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                }
                if let arrow = model.navTurnArrow {
                    MapPolyline(coordinates: arrow.path.map(\.cl))
                        .stroke(Theme.navTurn, style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: arrow.path.map(\.cl))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    Annotation("", coordinate: arrow.tip.cl, anchor: .center) {
                        Image(systemName: "arrowtriangle.up.fill")
                            .font(.system(size: 20, weight: .black))
                            .foregroundStyle(.white)
                            .shadow(color: Theme.navTurn, radius: 0, x: 1, y: 1)
                            .shadow(color: Theme.navTurn, radius: 1)
                            .rotationEffect(.degrees(arrow.bearing - cameraHeading))
                    }
                    .annotationTitles(.hidden)
                }

                if model.live?.returningHome != true {
                    ForEach(Array(model.vias.enumerated()), id: \.offset) { i, via in
                        Annotation(via.label, coordinate: via.coordinate.cl, anchor: .bottom) { ViaPin(number: i + 1) }
                            .annotationTitles(.hidden)
                    }
                }
                if let end = model.live?.route.coords.last {
                    Annotation("Arrivée", coordinate: end.cl, anchor: .center) { FinishPin() }
                        .annotationTitles(.hidden)
                }
                if let ghost = model.ghost(at: Date()) {
                    Annotation("Fantôme", coordinate: ghost.coordinate.cl, anchor: .center) { GhostDot() }
                        .annotationTitles(.hidden)
                }
                if !follow || puck == nil, let pose = model.navPose {
                    Annotation("Moi", coordinate: pose.coordinate.cl, anchor: .center) {
                        NavPuck().rotationEffect(.degrees(pose.heading - cameraHeading))
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass().mapControlVisibility(follow ? .hidden : .automatic)
            }
            .environment(\.colorScheme, model.isNightMap ? .dark : scheme)
            .overlay(alignment: .topLeading) {
                if follow, let puck {
                    NavPuck()
                        .position(puck)
                        .allowsHitTesting(false)
                }
            }
            .onMapCameraChange(frequency: .continuous) { context in
                cameraHeading = context.camera.heading
            }
            .onMapCameraChange(frequency: .onEnd) { _ in
                guard follow, let pose = model.navPose else { return }
                let point = proxy.convert(pose.coordinate.cl, to: .local)
                if let point { puck = point }
                calibrate(point, pose: pose)
            }
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { mapSize = geo.size }
                        .onChange(of: geo.size) { _, size in mapSize = size }
                }
            }
            .onChange(of: model.navPose) { _, pose in
                guard follow, let pose else { return }
                withAnimation(.linear(duration: 0.9)) { position = .camera(camera(for: pose)) }
            }
            .onChange(of: position.positionedByUser) { _, byUser in
                if byUser {
                    follow = false
                    overview = false
                }
            }
            .onChange(of: follow) { _, f in if f { recenter(animated: true) } }
            .onChange(of: overview) { _, o in if o { showOverview() } }
            .onAppear { recenter(animated: false) }
        }
    }

    /// Caméra inclinée, orientée dans le sens de la marche, le coureur dans le bas de l'écran.
    private func camera(for pose: NavPose) -> MapCamera {
        let distance = model.navCameraDistance
        let center = Geo.destination(pose.coordinate, bearing: pose.heading, distance: distance * lookAhead)
        return MapCamera(centerCoordinate: center.cl, distance: distance, heading: pose.heading, pitch: 60)
    }

    /// Ajuste le décalage de la caméra d'après la position réelle du coureur à l'écran
    /// (quelques essais au début de la sortie, puis plus rien).
    private func calibrate(_ point: CGPoint?, pose: NavPose) {
        let h = mapSize.height
        guard h > 0, calibrations < 10 else { return }
        let target = h * 0.68, middle = h / 2
        if let point, abs(point.y - target) <= h * 0.03 {
            calibrations = 10
            return
        }
        calibrations += 1
        if let point, point.y - middle > 8 {
            lookAhead = min(0.45, max(0, lookAhead * (target - middle) / (point.y - middle)))
        } else if point != nil {
            lookAhead = min(0.45, lookAhead + 0.06)
        } else {
            lookAhead *= 0.5
        }
        position = .camera(camera(for: pose))
    }

    private func recenter(animated: Bool) {
        if let pose = model.navPose {
            if animated {
                withAnimation(.easeInOut(duration: 0.6)) { position = .camera(camera(for: pose)) }
            } else {
                position = .camera(camera(for: pose))
            }
        } else if let route = model.live?.route.coords, let b = Geo.bounds(route) {
            position = .rect(MapScreen.visibleRect(southWest: b.southWest, northEast: b.northEast, bottomFraction: 0.3))
        }
    }

    private func showOverview() {
        let coords = model.navAhead + (model.navPose.map { [$0.coordinate] } ?? [])
        guard let b = Geo.bounds(coords.count > 1 ? coords : (model.live?.route.coords ?? [])) else { return }
        withAnimation(.easeInOut(duration: 0.7)) {
            position = .rect(MapScreen.visibleRect(southWest: b.southWest, northEast: b.northEast, bottomFraction: 0.32))
        }
    }
}

/// Le coureur : flèche dans le sens de la marche.
struct NavPuck: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: 44, height: 44)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            Circle()
                .fill(Theme.accent)
                .frame(width: 36, height: 36)
            Image(systemName: "location.north.fill")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(.white)
        }
        .accessibilityLabel("Ma position")
    }
}

/// Le fantôme qui court pile à l'allure visée.
struct GhostDot: View {
    var body: some View {
        Image(systemName: "figure.run")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Theme.accent)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Color.white.opacity(0.85)))
            .overlay(Circle().strokeBorder(Theme.accent.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [3, 3])))
            .opacity(0.9)
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            .accessibilityLabel("Fantôme à l’allure visée")
    }
}

struct FinishPin: View {
    var body: some View {
        Image(systemName: "flag.checkered")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Color.black))
            .overlay(Circle().stroke(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            .accessibilityLabel("Arrivée")
    }
}

struct NavCircleButton: View {
    let symbol: String
    let label: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint ?? Theme.accent)
                .frame(width: 50, height: 50)
                .background(Circle().fill(Color(uiColor: .systemBackground)))
                .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Bandeau du haut

/// Le prochain virage en très grand, comme sur Waze ou Plans.
struct NavTopBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.live?.rerouting == true {
                status(symbol: nil, title: "Recalcul de l’itinéraire…", subtitle: nil, background: Theme.navGreen)
            } else if let tracker = model.live?.tracker, tracker.isOffRoute {
                status(symbol: "exclamationmark.triangle.fill", title: "Hors parcours · \(Int(tracker.offRoute.rounded())) m",
                       subtitle: model.guidanceEnabled ? "Continue : Loop recalcule le chemin" : "Rejoins le tracé",
                       background: LinearGradient(colors: [Color.orange, Color(red: 0.9, green: 0.4, blue: 0)], startPoint: .top, endPoint: .bottom))
            } else if model.live?.finishAlerted == true {
                status(symbol: "flag.checkered", title: "Parcours bouclé !", subtitle: "Appuie sur Terminer pour enregistrer", background: Theme.navGreen)
            } else if !model.guidanceEnabled {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond")
                    Text("Guidage coupé").font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Activer") { model.guidanceEnabled = true }
                        .font(.subheadline.weight(.bold))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: Capsule())
            } else if let next = model.nextManeuver {
                maneuver(next.maneuver, distance: next.distance)
            } else {
                status(symbol: "arrow.up", title: "Suis le tracé", subtitle: nil, background: Theme.navGreen)
            }
        }
        .animation(.snappy, value: model.nextManeuver?.maneuver.id)
    }

    private func maneuver(_ m: Maneuver, distance: Double) -> some View {
        let sport = model.live?.plan.sport ?? .run
        let now = distance <= (sport == .bike ? 50 : 25)
        let arrive = m.kind == .arrive
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: m.symbol)
                    .font(.system(size: 48, weight: .heavy))
                    .frame(width: 66)
                    .symbolEffect(.bounce, value: now)
                VStack(alignment: .leading, spacing: 0) {
                    Text(arrive ? "Arrivée dans \(Navigation.shortDistance(distance))" : Navigation.shortDistance(distance))
                        .font(.system(size: arrive ? 28 : 38, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if arrive {
                        Text(model.live?.returningHome == true ? "Retour au départ" : "Fin du parcours")
                            .font(.title3.weight(.semibold))
                    } else {
                        Text(m.action)
                            .font(.title3.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if let street = m.street, !street.isEmpty, m.kind != .uturn {
                            Text(street)
                                .font(.title3.weight(.heavy))
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)

            if let then = model.thenManeuver {
                HStack(spacing: 8) {
                    Text("Puis").font(.subheadline.weight(.semibold)).opacity(0.85)
                    Image(systemName: then.symbol).font(.subheadline.weight(.heavy))
                    Text(then.street ?? then.action).font(.subheadline.weight(.bold)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(Color.black.opacity(0.22))
            }
        }
        .foregroundStyle(.white)
        .background(now ? Theme.navNow : Theme.navGreen)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 14, y: 5)
        .accessibilityElement(children: .combine)
    }

    private func status(symbol: String?, title: String, subtitle: String?, background: LinearGradient) -> some View {
        HStack(spacing: 14) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 30, weight: .bold)).frame(width: 44)
            } else {
                ProgressView().tint(.white).frame(width: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.8)
                if let subtitle { Text(subtitle).font(.subheadline.weight(.semibold)).opacity(0.9) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 14, y: 5)
    }
}

// MARK: - Séance guidée

/// L'étape de séance en cours : « Fractionné 3/6 · 400 m à 4:26 — reste 230 m ».
struct WorkoutStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let pos = model.workoutPosition, let workout = model.live?.workout {
            let step = pos.step
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title(step).uppercased())
                        .font(.caption.weight(.heavy))
                        .tracking(0.6)
                    Spacer()
                    Text(pos.isFinished ? "Terminé" : "reste")
                        .font(.caption.weight(.semibold))
                        .opacity(0.85)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(pos.isFinished ? "Séance terminée 🎉" : "\(Format.shortKm(step.distance)) à \(Format.pace(step.pace)) /km")
                        .font(.headline)
                    Spacer()
                    if !pos.isFinished {
                        Text(Navigation.shortDistance(pos.remaining))
                            .font(.system(size: 26, weight: .heavy, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                }
                ProgressView(value: pos.fraction)
                    .tint(.white)
                if !pos.isFinished, pos.index + 1 < workout.steps.count {
                    let next = workout.steps[pos.index + 1]
                    Text("Ensuite : \(next.name.lowercased()) \(Format.shortKm(next.distance))")
                        .font(.caption.weight(.semibold))
                        .opacity(0.85)
                }
            }
            .foregroundStyle(.white)
            .padding(12)
            .background(WorkoutStyle.color(step.kind), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
            .animation(.snappy, value: pos.index)
        }
    }

    private func title(_ step: WorkoutStep) -> String {
        if let rep = step.rep, let reps = step.reps, reps > 1 { return "\(step.name) \(rep)/\(reps)" }
        return step.name
    }
}

enum WorkoutStyle {
    static func color(_ kind: WorkoutStep.Kind) -> Color {
        switch kind {
        case .work: Color(red: 0.89, green: 0.25, blue: 0.27)
        case .recovery: Color(red: 0.2, green: 0.45, blue: 0.9)
        case .warmup, .cooldown: Color(red: 0.25, green: 0.55, blue: 0.55)
        case .steady: Theme.accent
        }
    }
}

// MARK: - Allure du moment

/// Allure (ou vitesse) des 30 dernières secondes, entourée de vert si on est dans l'objectif.
struct PaceBubble: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let sport = model.live?.plan.sport ?? .run
            let speed = model.live?.tracker.currentSpeed(at: context.date) ?? 0
            let value = sport.usesPace ? (speed > 0.5 ? Format.pace(1000 / speed) : "–:––") : (speed > 0.3 ? Format.speed(speed * 3.6) : "0")
            let cue: PaceCue? = speed > 0.5 ? model.currentTargetPace.map { Coach.paceCue(current: 1000 / speed, target: $0) } : nil
            VStack(spacing: -2) {
                Text(value)
                    .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(sport.usesPace ? "/km" : "km/h")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(6)
            .frame(width: 80, height: 80)
            .background(Circle().fill(Color(uiColor: .systemBackground)))
            .overlay(Circle().stroke(color(cue), lineWidth: 5))
            .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Allure actuelle")
        }
    }

    private func color(_ cue: PaceCue?) -> Color {
        switch cue {
        case .good: .green
        case .tooSlow: .orange
        case .tooFast: .blue
        case nil: Color(uiColor: .systemGray3)
        }
    }
}

// MARK: - Panneau du bas

/// Arrivée, temps et kilomètres restants ; tiré vers le haut : chrono, actions, fin de sortie.
struct NavBottomCard: View {
    @Environment(AppModel.self) private var model
    @Binding var confirmStop: Bool
    @Binding var confirmHome: Bool
    @Binding var showSOS: Bool
    @Binding var showOptions: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let s = model.liveStats(at: context.date)
            VStack(spacing: 12) {
                VStack(spacing: 10) {
                    Capsule()
                        .fill(Color(uiColor: .tertiaryLabel))
                        .frame(width: 40, height: 5)
                        .padding(.top, 8)
                    if let s { etaRow(s, now: context.date) }
                    ProgressView(value: s?.progress ?? 0)
                        .tint(Theme.accent)
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.snappy) { model.navExpanded.toggle() } }
                .gesture(
                    DragGesture(minimumDistance: 12).onEnded { v in
                        withAnimation(.snappy) {
                            if v.translation.height < -25 { model.navExpanded = true }
                            if v.translation.height > 25 { model.navExpanded = false }
                        }
                    }
                )

                if model.navExpanded {
                    expanded(s, now: context.date)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Color(uiColor: .systemBackground))
                .shadow(color: .black.opacity(0.18), radius: 16, y: -3)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    /// Comme dans Plans : heure d'arrivée, temps restant, distance restante.
    private func etaRow(_ s: LiveStats, now: Date) -> some View {
        let left = model.timeRemaining(s)
        return HStack(alignment: .center) {
            cell(left.map { now.addingTimeInterval($0).formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_FR"))) } ?? "–",
                 "arrivée", tint: .green)
            Spacer()
            cell(left.map { Format.duration($0) } ?? "–", "restantes")
            Spacer()
            cell(s.remaining.map { Format.distance($0, digits: 1) } ?? Format.distance(s.distance, digits: 2), s.remaining == nil ? "faits" : "restants")
            Spacer()
            Image(systemName: model.navExpanded ? "chevron.down" : "chevron.up")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
                .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                .accessibilityLabel(model.navExpanded ? "Réduire" : "Plus d’options")
        }
    }

    private func cell(_ value: String, _ label: String, tint: Color? = nil) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint ?? .primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func expanded(_ s: LiveStats?, now: Date) -> some View {
        let sport = model.live?.plan.sport ?? .run
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                StatTile(value: Format.clock(s?.elapsed ?? 0), label: model.isPaused ? "en pause" : "chrono",
                         tint: model.isPaused ? Color.orange : nil)
                StatTile(value: Format.decimal((s?.distance ?? 0) / 1000, 2), label: "km faits")
                StatTile(value: average(s, sport: sport), label: sport.usesPace ? "allure moy." : "km/h moy.")
                if let s, s.distance >= 100 {
                    StatTile(value: Format.gap(s.delta), label: s.delta > 0 ? "retard" : "avance", tint: s.delta > 0 ? Color.orange : Color.green)
                } else {
                    StatTile(value: "–", label: "objectif")
                }
            }

            if let ghost = model.ghost(at: now) {
                Label(ghost.gap >= 0 ? "Tu as \(Navigation.shortDistance(ghost.gap)) d’avance sur ton fantôme"
                                     : "Ton fantôme a \(Navigation.shortDistance(-ghost.gap)) d’avance",
                      systemImage: "figure.run")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ghost.gap >= 0 ? Color.green : Color.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                Button { model.togglePause() } label: {
                    Label(model.isPaused ? "Reprendre" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)

                Button { confirmStop = true } label: {
                    Label("Terminer", systemImage: "stop.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
            .controlSize(.large)

            HStack(spacing: 6) {
                RoundAction(symbol: "house.fill", title: model.live?.returningHome == true ? "Retour" : "Rentrer") { confirmHome = true }
                RoundAction(symbol: "music.note", title: "Musique", tint: model.settings.musicApp?.tint) { model.launchMusic() }
                RoundAction(symbol: model.guidanceEnabled ? "arrow.triangle.turn.up.right.diamond.fill" : "arrow.triangle.turn.up.right.diamond",
                            title: model.guidanceEnabled ? "Guidage" : "Sans guidage",
                            tint: model.guidanceEnabled ? Theme.accent : Color.secondary) { model.guidanceEnabled.toggle() }
                RoundAction(symbol: "slider.horizontal.3", title: "Options") { showOptions = true }
                RoundAction(symbol: "sos", title: "SOS", tint: .red) { showSOS = true }
            }
        }
    }

    private func average(_ s: LiveStats?, sport: Sport) -> String {
        guard let s, s.averageSpeed > 0.3 else { return sport.usesPace ? "–:––" : "–" }
        return sport.usesPace ? Format.pace(1000 / s.averageSpeed) : Format.speed(s.averageSpeed * 3.6)
    }
}

/// Petit bouton rond avec sa légende.
struct RoundAction: View {
    let symbol: String
    let title: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint ?? Theme.accent)
                    .frame(width: 48, height: 48)
                    .background((tint ?? Theme.accent).opacity(0.12), in: Circle())
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
