import Foundation
import Testing
@testable import LoopCore

let paris = Coordinate(48.8566, 2.3522)
let lyon = Coordinate(45.764, 4.8357)

// MARK: - Objectif et formats

@Test("la troisième valeur se déduit des deux autres") func test01() {
    var t = Target(distanceKm: 10, speedKmh: 10)
    #expect(t.computed == .duration)
    #expect(Int(t.durationSec.rounded()) == 3600)

    t.set(.pace, 12)                  // allure + distance → durée recalculée
    #expect(Int(t.durationSec.rounded()) == 3000)

    t.set(.duration, 2700)            // 45 min à 12 km/h → distance recalculée
    #expect(t.computed == .distance)
    #expect(abs(t.distanceKm - 9) < 1e-9)

    t.set(.distance, 21.1)            // distance + durée → allure recalculée
    t.set(.duration, 6300)
    #expect(t.computed == .pace)
    #expect(abs(t.speedKmh - 12.057) < 0.001)
}

@Test("changer de sport garde la distance") func test02() {
    var t = Target(distanceKm: 8, speedKmh: 10)
    t.switchSport(speedKmh: 20)
    #expect(t.distanceKm == 8)
    #expect(Int(t.durationSec.rounded()) == 1440)
}

@Test("formats à la française") func test03() {
    #expect(Format.pace(330) == "5:30")
    #expect(Format.pace(Format.paceFromSpeed(12)) == "5:00")
    #expect(Format.speed(18.46) == "18,5")
    #expect(Format.speed(20) == "20")
    #expect(Format.distance(850) == "850 m")
    #expect(Format.distance(5240) == "5,24 km")
    #expect(Format.distance(42195, digits: 1) == "42,2 km")
    #expect(Format.duration(2700) == "45 min")
    #expect(Format.duration(3900) == "1 h 05")
    #expect(Format.clock(3930) == "1:05:30")
    #expect(Format.clock(332) == "05:32")
    #expect(Format.gap(-65) == "1:05")
    #expect(Format.parse("5,5") == 5.5)
    #expect(Format.parse("") == nil)
    #expect(Format.parse("abc") == nil)
    #expect(Format.spokenDuration(83) == "1 minute 23 secondes")
    #expect(Format.plausibility(.run, speedKmh: 11) == nil)
    #expect(Format.plausibility(.walk, speedKmh: 15)?.contains("rapide") == true)
}

// MARK: - Géométrie

@Test("distances et caps") func test04() {
    let d = Geo.distance(paris, lyon)
    #expect(d > 390_000 && d < 395_000)
    let p = Geo.destination(paris, bearing: 90, distance: 1000)
    #expect(abs(Geo.distance(paris, p) - 1000) < 0.5)
    #expect(abs(Geo.bearing(paris, p) - 90) < 0.1)
    #expect(Geo.compassName(44) == "le nord-est")
}

@Test("supprime les culs-de-sac mais garde la boucle") func test05() {
    let a = paris
    let b = Geo.destination(a, bearing: 0, distance: 500)
    let c = Geo.destination(b, bearing: 90, distance: 500)
    let spur = Geo.destination(c, bearing: 90, distance: 200)
    let d = Geo.destination(c, bearing: 180, distance: 500)
    #expect(Geo.removeBacktracks([a, b, c, spur, c, d, a]) == [a, b, c, d, a])
    let lollipop = [a, b, c, d, b, a]
    #expect(Geo.removeBacktracks(lollipop) == lollipop)
}

@Test("projection, découpe et simplification") func test06() {
    let line = [paris, Geo.destination(paris, bearing: 90, distance: 1000), Geo.destination(paris, bearing: 90, distance: 2000)]
    let cum = Geo.cumulative(line)
    let off = Geo.destination(Geo.destination(paris, bearing: 90, distance: 1500), bearing: 0, distance: 30)
    let near = Geo.nearest(on: line, cumulative: cum, to: off)
    #expect(abs(near.along - 1500) < 2)
    #expect(abs(near.distance - 30) < 1)
    #expect(abs(Geo.length(Geo.slice(line, length: 1250)) - 1250) < 0.5)
    #expect(Geo.resample(line, count: 5).count == 5)
    #expect(Geo.simplify(line, tolerance: 1).count == 2)
    let b = Geo.destination(paris, bearing: 0, distance: 1000)
    #expect(Geo.overlapRatio([paris, b, paris]) > 0.99)
}

// MARK: - Génération de parcours (serveur simulé)

/// Faux OSRM : relie les points en ligne droite avec un détour, comme de vraies rues.
struct FakeOSRM: HTTPClient {
    func get(_ url: URL) async throws -> (Data, Int) {
        let s = url.absoluteString
        let part = s.components(separatedBy: "/driving/")[1].components(separatedBy: "?")[0]
        let pts = part.split(separator: ";").map { pair -> Coordinate in
            let v = pair.split(separator: ",").map { Double($0)! }
            return Coordinate(v[1], v[0])
        }
        var coords: [Coordinate] = []
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            let mid = Geo.destination(Coordinate((a.lat + b.lat) / 2, (a.lng + b.lng) / 2),
                                      bearing: (Geo.bearing(a, b) + 90).truncatingRemainder(dividingBy: 360),
                                      distance: Geo.distance(a, b) * 0.42)
            coords += [a, mid]
        }
        coords.append(pts[pts.count - 1])
        let json = #"{"code":"Ok","routes":[{"geometry":{"coordinates":["# +
            coords.map { "[\($0.lng),\($0.lat)]" }.joined(separator: ",") + "]}}]}"
        return (Data(json.utf8), 200)
    }
}

struct NoRouteServer: HTTPClient {
    func get(_ url: URL) async throws -> (Data, Int) { (Data(#"{"code":"NoRoute"}"#.utf8), 400) }
}

@Test("une boucle converge vers la distance demandée") func test07() async throws {
    let gen = RouteGenerator(client: FakeOSRM())
    let r = try await gen.loop(start: lyon, target: 10_000, profile: .foot, bearing: 45, direction: 1, seed: 1)
    #expect(r.error <= 0.04)
    #expect(Geo.distance(r.coords.first!, lyon) < 1)
    #expect(Geo.distance(r.coords.last!, lyon) < 1)
}

@Test("aller-retour symétrique de la bonne longueur") func test08() async throws {
    let gen = RouteGenerator(client: FakeOSRM())
    let r = try await gen.outAndBack(start: lyon, target: 8000, profile: .foot, bearing: 120)
    #expect(abs(r.distance - 8000) < 50)
    #expect(Geo.distance(r.coords.last!, lyon) < 1)
}

@Test("trois propositions dans des directions différentes") func test09() async throws {
    let gen = RouteGenerator(client: FakeOSRM())
    let list = try await gen.generate(start: lyon, target: 6000, profile: .bike, type: .loop, count: 3, baseBearing: 0, seed: 3)
    #expect(list.count == 3)
    let headings = list.map(\.heading).sorted()
    #expect(headings[2] - headings[0] > 60)
}

@Test("message clair quand aucun chemin n’existe") func test10() async {
    let gen = RouteGenerator(client: NoRouteServer())
    await #expect(throws: RoutingError.self) {
        try await gen.generate(start: lyon, target: 5000, profile: .foot, type: .loop)
    }
}

@Test("dénivelé lissé") func test11() {
    let raw = [100, 101, 100, 101, 100, 110, 120, 130, 120, 110, 100].enumerated().map {
        ElevationSample(along: Double($0.offset) * 100, ele: Double($0.element))
    }
    let e = ElevationProfile(raw: raw)
    #expect(e.gain >= 20 && e.gain <= 30)
    #expect(abs(e.gain - e.loss) <= 4)
}

// MARK: - Suivi en direct

func runAlong(_ tracker: inout Tracker, _ coords: [Coordinate], speed: Double, from t0: Date, offset: Double = 0) -> (Date, [SplitEvent]) {
    let cum = Geo.cumulative(coords)
    let total = cum.last!
    var events: [SplitEvent] = []
    var t = t0
    var d = 0.0
    while d <= total {
        var p = Geo.point(at: d, on: coords, cumulative: cum)
        if offset > 0 { p = Geo.destination(p, bearing: 0, distance: offset) }
        events += tracker.add(Fix(coordinate: p, accuracy: 5, time: t))
        t = t.addingTimeInterval(2)
        d += speed * 2
    }
    return (t, events)
}

@Test("distance, tours et avance sur l’objectif") func test12() {
    let route = [paris, Geo.destination(paris, bearing: 90, distance: 3000)]
    var tr = Tracker(route: route, targetSpeedKmh: 10, splitKm: 1)
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    tr.start(at: t0)
    let (end, events) = runAlong(&tr, route, speed: 12 / 3.6, from: t0)   // 12 km/h pour un objectif à 10
    let s = tr.stats(at: end)
    #expect(abs(s.distance - 3000) < 15)
    #expect(events.count == 2)
    #expect(s.delta < 0)
    #expect((s.progress ?? 0) > 0.98)
    #expect(s.offRoute == 0)
}

@Test("la pause ne compte ni le temps ni la distance") func test13() {
    var tr = Tracker(route: nil, targetSpeedKmh: 10)
    let t0 = Date(timeIntervalSince1970: 0)
    tr.start(at: t0)
    tr.add(Fix(coordinate: paris, accuracy: 5, time: t0))
    let p1 = Geo.destination(paris, bearing: 0, distance: 100)
    tr.add(Fix(coordinate: p1, accuracy: 5, time: t0 + 30))
    tr.pause(at: t0 + 30)
    let p2 = Geo.destination(p1, bearing: 0, distance: 500)
    tr.add(Fix(coordinate: p2, accuracy: 5, time: t0 + 90))
    tr.resume(at: t0 + 90)
    #expect(Int(tr.elapsed(at: t0 + 90).rounded()) == 30)
    let p3 = Geo.destination(p2, bearing: 0, distance: 100)
    tr.add(Fix(coordinate: p3, accuracy: 5, time: t0 + 120))
    tr.add(Fix(coordinate: Geo.destination(p3, bearing: 0, distance: 100), accuracy: 5, time: t0 + 150))
    #expect(abs(tr.distance - 200) < 2)
}

@Test("ignore les positions imprécises et les sauts GPS") func test14() {
    var tr = Tracker(route: nil, targetSpeedKmh: 10)
    let t0 = Date(timeIntervalSince1970: 0)
    tr.start(at: t0)
    tr.add(Fix(coordinate: paris, accuracy: 5, time: t0))
    tr.add(Fix(coordinate: Geo.destination(paris, bearing: 0, distance: 2000), accuracy: 5, time: t0 + 2))
    tr.add(Fix(coordinate: Geo.destination(paris, bearing: 0, distance: 60), accuracy: 120, time: t0 + 20))
    #expect(tr.distance == 0)
}

@Test("détecte la sortie de parcours") func test15() {
    let route = [paris, Geo.destination(paris, bearing: 90, distance: 2000)]
    var tr = Tracker(route: route, targetSpeedKmh: 10)
    let t0 = Date(timeIntervalSince1970: 0)
    tr.start(at: t0)
    _ = runAlong(&tr, route, speed: 3, from: t0, offset: 120)
    #expect(tr.isOffRoute)
}

@Test("sauvegarde et reprise de l’activité") func test16() throws {
    let route = [paris, Geo.destination(paris, bearing: 90, distance: 2000)]
    var tr = Tracker(route: route, targetSpeedKmh: 10)
    let t0 = Date(timeIntervalSince1970: 0)
    tr.start(at: t0)
    _ = runAlong(&tr, [paris, Geo.destination(paris, bearing: 90, distance: 1200)], speed: 3, from: t0)
    let copy = try JSONDecoder().decode(Tracker.self, from: JSONEncoder().encode(tr))
    #expect(copy.distance == tr.distance)
    #expect(copy.splits.count == 1)
    #expect(copy.stats(at: t0 + 800).remaining == tr.stats(at: t0 + 800).remaining)
}

// MARK: - GPX

@Test("export GPX") func test17() {
    let route = GPX.route(name: "Course <5 km> & co", coords: [paris, lyon])
    #expect(route.contains("<name>Course &lt;5 km&gt; &amp; co</name>"))
    #expect(route.components(separatedBy: "<trkpt ").count == 3)
    let act = GPX.activity(name: "Course du soir",
                           points: [TrackPoint(lat: 48.1, lng: 2.1, time: Date(timeIntervalSince1970: 1_767_290_400), ele: 35)],
                           type: "running")
    #expect(act.contains("<time>2026-01-01T18:00:00.000Z</time></trkpt>"))
    #expect(act.contains("<type>running</type>"))
    #expect(GPX.filename("Vélo 40 km vers l’est") == "velo-40-km-vers-l-est.gpx")
}

// MARK: - Vrais serveurs (BOUCLE_LIVE=1 swift test)

@Test("vrais serveurs : boucle de 6 km et profil", .enabled(if: ProcessInfo.processInfo.environment["BOUCLE_LIVE"] != nil))
func testLiveServers() async throws {
    let start = Coordinate(44.8386, -0.6436)
    let routes = try await RouteGenerator().generate(start: start, target: 6000, profile: .foot, type: .loop)
    #expect(!routes.isEmpty)
    for r in routes { print("parcours", Format.distance(r.distance, digits: 2), r.directionText, "écart", Int(r.error * 100), "%") }
    #expect(routes[0].error < 0.1)
    if let e = try? await ElevationService().profile(for: routes[0].coords) {
        print("D+", e.gain, "m")
    }
    for m in routes[0].guidance.prefix(8) { print("guidage", Int(m.along), "m :", m.instruction) }
    #expect(routes[0].guidance.count >= 3)
    let via = Geo.destination(start, bearing: 30, distance: 1200)
    let withVia = try await RouteGenerator().generate(start: start, target: 7000, profile: .foot, type: .loop, via: [via])
    print("avec point de passage :", withVia.map { Format.distance($0.distance, digits: 2) })
    #expect(Geo.nearest(on: withVia[0].coords, cumulative: Geo.cumulative(withVia[0].coords), to: via).distance < 80)
    let w = try await WeatherService().current(at: start)
    print("météo", w.summary, w.temperature, "°C, vent", w.wind, "pluie", w.rainChance, "%")
}

// MARK: - Modes d'objectif

@Test("le mode garde les deux valeurs choisies")
func testGoalModes() {
    var t = Target(distanceKm: 10, speedKmh: 10)
    t.setMode(.chrono)
    t.apply(.duration, 3000, mode: .chrono)               // 10 km en 50 min → 12 km/h
    #expect(abs(t.speedKmh - 12) < 1e-9)
    t.apply(.distance, 5, mode: .chrono)                  // 5 km en 50 min → 6 km/h
    #expect(abs(t.speedKmh - 6) < 1e-9)
    t.setMode(.duration)
    t.apply(.pace, 10, mode: .duration)                   // 50 min à 10 km/h → 8,33 km
    #expect(abs(t.distanceKm - 50.0 / 6) < 1e-9)
}

// MARK: - Records, stats, badges

/// Trace synthétique : 1 point tous les 10 m, à vitesse constante (m/s), vers l'est.
func syntheticTrack(meters: Double, speed: Double, start: Date, ele: ((Double) -> Double)? = nil) -> [TrackPoint] {
    var pts: [TrackPoint] = []
    var d = 0.0
    while d <= meters {
        let c = Geo.destination(paris, bearing: 90, distance: d)
        pts.append(TrackPoint(lat: c.lat, lng: c.lng, time: start.addingTimeInterval(d / speed), ele: ele?(d)))
        d += 10
    }
    return pts
}

func makeActivity(_ sport: Sport = .run, km: Double, speed: Double, date: Date, target: Double = 10) -> Activity {
    var a = Activity(date: date, sport: sport, duration: km * 1000 / speed, distance: km * 1000, targetSpeedKmh: target,
                     splitKm: 1, splits: [], points: syntheticTrack(meters: km * 1000, speed: speed, start: date))
    a.analyze()
    return a
}

@Test("meilleur temps sur une distance, même au milieu de la sortie")
func testBestEffort() {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    // 2 km lents (3 m/s) puis 6 km rapides (4 m/s)
    var pts = syntheticTrack(meters: 2000, speed: 3, start: t0)
    let fastStart = t0.addingTimeInterval(2000 / 3)
    for p in syntheticTrack(meters: 6000, speed: 4, start: fastStart).dropFirst() {
        let c = Geo.destination(Coordinate(p.lat, p.lng), bearing: 90, distance: 2000)
        pts.append(TrackPoint(lat: c.lat, lng: c.lng, time: p.time, ele: nil))
    }
    let best5k = Records.bestTime(points: pts, distance: 5000)!
    #expect(abs(best5k - 1250) < 3)          // 5 km à 4 m/s
    #expect(Records.bestTime(points: pts, distance: 10_000) == nil)
    let efforts = Records.efforts(points: pts, sport: .run)
    #expect(efforts["1k"] != nil && efforts["5k"] != nil && efforts["10k"] == nil)
}

@Test("records personnels et records battus")
func testPersonalRecords() {
    let d1 = Date(timeIntervalSince1970: 1_700_000_000)
    let slow = makeActivity(km: 6, speed: 3, date: d1)
    let fast = makeActivity(km: 5.2, speed: 3.5, date: d1.addingTimeInterval(86_400))
    let prs = Records.personal([slow, fast], sport: .run)
    let pr5k = prs.first { $0.key == "5k" }!
    #expect(pr5k.activityID == fast.id)
    let improvements = Records.improvements(by: fast, previous: [slow])
    #expect(improvements.contains { $0.key == "5k" && $0.previous != nil })
    #expect(Records.longest([slow, fast], sport: .run)?.id == slow.id)
}

@Test("semaines, totaux, série et tendance d’allure")
func testStats() {
    let cal = Stats.calendar(timeZone: TimeZone(identifier: "Europe/Paris")!)
    let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 12))!   // jeudi
    let thisWeek = makeActivity(km: 5, speed: 3, date: cal.date(byAdding: .day, value: -1, to: now)!)
    let lastWeek = makeActivity(km: 8, speed: 3.2, date: cal.date(byAdding: .day, value: -8, to: now)!)
    let twoWeeks = makeActivity(km: 10, speed: 3.4, date: cal.date(byAdding: .day, value: -15, to: now)!)
    let old = makeActivity(km: 3, speed: 3, date: cal.date(byAdding: .day, value: -60, to: now)!)
    let all = [thisWeek, lastWeek, twoWeeks, old]
    let weeks = Stats.weeks(all, count: 4, now: now, calendar: cal)
    #expect(weeks.count == 4)
    #expect(abs(weeks.last!.distance - 5000) < 1)
    #expect(abs(weeks[2].distance - 8000) < 1)
    #expect(Stats.weekStreak(all, now: now, calendar: cal) == 3)
    // sans sortie cette semaine, la série court encore depuis la semaine dernière
    #expect(Stats.weekStreak([lastWeek, twoWeeks], now: now, calendar: cal) == 2)
    #expect(Stats.totals(all).count == 4)
    let trend = Stats.paceTrend(all, sport: .run)
    #expect(trend.count == 4 && trend.last!.date == thisWeek.date)
}

@Test("badges débloqués dans l’ordre")
func testBadges() {
    let cal = Stats.calendar(timeZone: TimeZone(identifier: "Europe/Paris")!)
    let early = cal.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 6, minute: 30))!
    let a1 = makeActivity(km: 5.1, speed: 3, date: early, target: 10.8)
    let ctx = Badges.Context(savedRoutes: 0, calendar: cal)
    let badges = Badges.evaluate([a1], context: ctx)
    #expect(badges.first { $0.id == "first" }?.isUnlocked == true)
    #expect(badges.first { $0.id == "run5k" }?.isUnlocked == true)
    #expect(badges.first { $0.id == "early" }?.isUnlocked == true)
    #expect(badges.first { $0.id == "run10k" }?.isUnlocked == false)
    #expect(badges.first { $0.id == "five" }?.progressText == "1 / 5 sorties")
    let a2 = makeActivity(km: 10.2, speed: 3.2, date: early.addingTimeInterval(86_400 * 2 + 3600 * 12), target: 11.5)
    let fresh = Badges.newlyUnlocked(by: a2, previous: [a1], context: ctx)
    #expect(fresh.contains { $0.id == "run10k" })
    #expect(!fresh.contains { $0.id == "first" })
}

@Test("dénivelé GPS lissé et kilométrage du matériel")
func testElevationAndGear() {
    let t0 = Date(timeIntervalSince1970: 0)
    // montée régulière de 100 m sur 2 km avec un bruit de ±1 m
    let pts = syntheticTrack(meters: 2000, speed: 3, start: t0) { d in d / 20 + (Int(d / 10) % 2 == 0 ? 1 : -1) }
    let gain = Activity.elevationGain(pts) ?? 0
    #expect(gain >= 90 && gain <= 102)
    var shoes = Gear(name: "Pegasus", kind: .shoes, startKm: 100)
    var a = makeActivity(km: 10, speed: 3, date: t0)
    a.gearID = shoes.id
    #expect(abs(shoes.kilometers(in: [a]) - 110) < 0.01)
    shoes.limitKm = 220
    #expect(abs(shoes.wear(in: [a]) - 0.5) < 0.001)
}

@Test("les anciennes sauvegardes d’activité restent lisibles")
func testActivityDecodingBackwardCompatible() throws {
    let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","date":0,"sport":"run","duration":1800,"distance":5000,"targetSpeedKmh":10,"splitKm":1,"splits":[360],"points":[]}"#
    let a = try JSONDecoder().decode(Activity.self, from: Data(json.utf8))
    #expect(a.title == nil && a.efforts == nil)
    #expect(a.name.hasPrefix("Course"))
}

// MARK: - Guidage GPS

/// Tracé en L : 400 m vers l'est puis 400 m vers le sud (virage à droite).
func lShape() -> [Coordinate] {
    var pts: [Coordinate] = []
    for d in stride(from: 0.0, through: 400, by: 20) { pts.append(Geo.destination(paris, bearing: 90, distance: d)) }
    let corner = pts.last!
    for d in stride(from: 20.0, through: 400, by: 20) { pts.append(Geo.destination(corner, bearing: 180, distance: d)) }
    return pts
}

@Test("virage à droite détecté, avec le nom de la rue")
func testManeuvers() {
    let path = lShape()
    let corner = path[20]
    let steps = [RouteStep(location: corner, type: "turn", modifier: "right", name: "Rue de la Paix")]
    let m = Navigation.maneuvers(for: path, steps: steps, type: .loop)
    #expect(m.count == 2)
    #expect(m[0].kind == .turn && m[0].isRight)
    #expect(abs(m[0].along - 400) < 25)
    #expect(m[0].instruction == "Tourne à droite sur Rue de la Paix")
    #expect(m[1].kind == .arrive)
    #expect(Navigation.next(m, after: 100)?.id == m[0].id)
    #expect(Navigation.next(m, after: 420)?.kind == .arrive)
    #expect(Navigation.spokenDistance(118) == "120 mètres")
    #expect(Navigation.shortDistance(1240) == "1,2 km")
}

@Test("une courbe douce sans étape n’est pas annoncée ; demi-tour en aller-retour")
func testManeuverFiltering() {
    // courbe de 45° sans étape du serveur
    var curve: [Coordinate] = []
    for d in stride(from: 0.0, through: 300, by: 20) { curve.append(Geo.destination(paris, bearing: 90, distance: d)) }
    let bend = curve.last!
    for d in stride(from: 20.0, through: 300, by: 20) { curve.append(Geo.destination(bend, bearing: 135, distance: d)) }
    #expect(Navigation.maneuvers(for: curve, steps: [], type: .loop).filter { $0.kind == .turn }.isEmpty)
    // aller-retour : demi-tour au bout
    let out = (0...20).map { Geo.destination(paris, bearing: 0, distance: Double($0) * 25) }
    let back = out + out.dropLast().reversed()
    let m = Navigation.maneuvers(for: back, steps: [], type: .outAndBack)
    #expect(m.contains { $0.kind == .uturn && abs($0.along - 500) < 30 })
}

@Test("rues déjà empruntées")
func testNovelty() {
    let known = (0...40).map { Geo.destination(paris, bearing: 90, distance: Double($0) * 25) }
    let grid = Novelty.Grid(tracks: [known])
    #expect(grid.familiarity(of: known) > 0.95)
    let elsewhere = (0...40).map { Geo.destination(Geo.destination(paris, bearing: 0, distance: 600), bearing: 90, distance: Double($0) * 25) }
    #expect(grid.familiarity(of: elsewhere) < 0.05)
}

@Test("boucle passant par un point imposé")
func testLoopThroughVia() async throws {
    let gen = RouteGenerator(client: FakeOSRM())
    let via = Geo.destination(lyon, bearing: 60, distance: 1500)
    let routes = try await gen.generate(start: lyon, target: 8000, profile: .foot, type: .loop, count: 3, seed: 5, via: [via])
    #expect(!routes.isEmpty)
    for r in routes {
        let cum = Geo.cumulative(r.coords)
        #expect(Geo.nearest(on: r.coords, cumulative: cum, to: via).distance < 5)
        #expect(r.error < 0.2)
    }
    let ob = try await gen.outAndBack(start: lyon, target: 6000, profile: .foot, bearing: 0, via: [via])
    #expect(Geo.nearest(on: ob.coords, cumulative: Geo.cumulative(ob.coords), to: via).distance < 5)
}

@Test("recalcul : on rejoint le parcours plus loin, la distance parcourue est gardée")
func testRerouteAndReplaceRoute() async throws {
    let gen = RouteGenerator(client: FakeOSRM())
    let route = PlannedRoute(coords: lShape(), distance: 800, error: 0, type: .loop)
    let off = Geo.destination(Geo.destination(paris, bearing: 90, distance: 200), bearing: 0, distance: 150)
    let updated = try await gen.reroute(from: off, onto: route, along: 200, profile: .foot)
    #expect(Geo.distance(updated.coords.first!, off) < 1)
    #expect(Geo.distance(updated.coords.last!, route.coords.last!) < 1)
    var tr = Tracker(route: route.coords, targetSpeedKmh: 10)
    tr.start(at: Date(timeIntervalSince1970: 0))
    _ = runAlong(&tr, Array(route.coords.prefix(11)), speed: 3, from: Date(timeIntervalSince1970: 0))
    let done = tr.distance
    tr.replaceRoute(updated.coords)
    #expect(tr.distance == done)
    let s = tr.stats(at: Date(timeIntervalSince1970: 1000))
    #expect(abs((s.remaining ?? 0) - updated.distance) < 1)
    #expect((s.progress ?? 0) > 0.1 && (s.progress ?? 1) < 0.5)
}

@Test("météo : lecture et conseils")
func testWeather() throws {
    let json = """
    {"utc_offset_seconds":3600,
     "current":{"time":"2026-12-04T16:00","temperature_2m":6.4,"apparent_temperature":2.1,"wind_speed_10m":18,"weather_code":61,"is_day":1},
     "hourly":{"time":["2026-12-04T16:00","2026-12-04T17:00","2026-12-04T18:00","2026-12-04T22:00"],"precipitation_probability":[40,70,55,90]},
     "daily":{"sunrise":["2026-12-04T08:21","2026-12-05T08:22"],"sunset":["2026-12-04T16:56","2026-12-05T16:56"]}}
    """
    let w = try WeatherService.parse(Data(json.utf8))
    #expect(w.rainChance == 70)
    #expect(w.summary == "Pluie")
    let now = Date(timeIntervalSince1970: 1_796_400_000) // n'importe : on teste avec l'heure de la météo
    _ = now
    let sixteen = ISO8601DateFormatter().date(from: "2026-12-04T15:00:00Z")!
    #expect(w.advice(duration: 3600, now: sixteen)?.contains("nuit") == true)       // coucher à 16:56 pendant la sortie
    #expect(w.advice(duration: 600, now: sixteen)?.contains("Pluie probable") == true)
}

// MARK: - Coach

@Test("séance de fractionné : résumé, distance et étape en cours")
func testWorkout() {
    let zones = PaceZones(raceMeters: 10_000, goalTime: 50 * 60)
    #expect(abs(zones.race - 300) < 0.01)
    #expect(zones.interval < zones.tempo && zones.tempo < zones.race * 1.05 && zones.race < zones.long && zones.long < zones.easy)
    let w = Coach.intervals(reps: 6, distance: 400, recovery: 200, zones: zones, level: .regular)
    #expect(w.title == "Fractionné 6 × 400 m")
    #expect(w.steps.count == 1 + 6 + 5 + 1)
    #expect(abs(w.distance - (2000 + 2400 + 1000 + 1500)) < 0.1)
    #expect(w.summary.hasPrefix("2 km d’échauffement · 6 × 400 m à "))
    #expect(w.summary.hasSuffix("(récup 200 m) · 1,5 km de retour au calme"))
    let p = w.position(at: 2000 + 400 + 200 + 150)!     // 2e fraction, 150 m faits
    #expect(p.step.kind == .work && p.step.rep == 2 && p.step.reps == 6)
    #expect(abs(p.remaining - 250) < 0.01)
    #expect(w.position(at: 99_999)!.isFinished)
    #expect(w.steps.map(\.id) == Array(0..<w.steps.count))
}

@Test("chrono conseillé et conseils d’allure")
func testCoachGoal() {
    // record 5 km en 25:00 → 10 km prédit ≈ 52:07, amélioré de 3 % ≈ 50:33 → arrondi à la minute
    let goal = Coach.suggestedGoal(for: .k10, level: .regular, bests: [(5000, 1500), (1000, 270)])
    #expect(goal == 51 * 60)
    #expect(Coach.suggestedGoal(for: .k5, level: .beginner, bests: []) == 33 * 60)
    #expect(Coach.paceCue(current: 320, target: 300) == .tooSlow)
    #expect(Coach.paceCue(current: 280, target: 300) == .tooFast)
    #expect(Coach.paceCue(current: 305, target: 300) == .good)
    #expect(Coach.spokenPace(275) == "4 minutes 35")
    #expect(Format.shortKm(1500) == "1,5 km" && Format.shortKm(2000) == "2 km" && Format.shortKm(400) == "400 m")
}

@Test("plan semi : semaines, jours, sortie longue, course le jour J")
func testPlan() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Paris")!
    let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!   // jeudi
    let race = cal.date(from: DateComponents(year: 2027, month: 3, day: 7, hour: 9))!      // dimanche
    let plan = Coach.makePlan(race: .half, goalTime: 105 * 60, raceDate: race, level: .regular, perWeek: 4, today: today, calendar: cal)
    #expect(plan.weeks == 14)
    #expect(plan.sessions.allSatisfy { $0.date >= cal.startOfDay(for: today) && $0.date <= cal.startOfDay(for: race) })
    #expect(plan.sessions.last?.workout.kind == .race)
    #expect(plan.sessions.last.map { cal.isDate($0.date, inSameDayAs: race) } == true)
    #expect(abs((plan.sessions.last?.workout.distance ?? 0) - 21_097.5) < 0.1)
    // semaine 1 entamée : seules les séances à partir d'aujourd'hui (jeudi) restent
    #expect(plan.sessions(inWeek: 1).count < 4)
    #expect(plan.sessions(inWeek: 3).count == 4)
    // la sortie longue est le dimanche et reste sous le plafond
    let longs = plan.sessions.filter { $0.workout.kind == .long }
    #expect(!longs.isEmpty && longs.allSatisfy { cal.component(.weekday, from: $0.date) == 1 })
    #expect(longs.allSatisfy { $0.workout.distance <= 19_000 })
    // le volume monte puis s'allège avant la course
    #expect(plan.distance(ofWeek: 10) > plan.distance(ofWeek: 2))
    #expect(plan.distance(ofWeek: 13) < plan.distance(ofWeek: 11))
    #expect(plan.sessions.contains { $0.workout.kind == .intervals } && plan.sessions.contains { $0.workout.kind == .tempo })
    #expect(plan.next(from: today, calendar: cal) == plan.sessions.first)
    var done = plan
    done.markDone(plan.sessions[0].id, activity: nil, at: today)
    #expect(done.doneCount == 1 && done.next(from: today, calendar: cal) == plan.sessions[1])
    #expect(plan.week(at: race, calendar: cal) == 14)
    for s in plan.sessions { #expect(s.workout.distance >= 3000) }
}

@Test("portion de tracé entre deux abscisses")
func testSubpath() {
    let coords = [paris, Geo.destination(paris, bearing: 90, distance: 100), Geo.destination(paris, bearing: 90, distance: 300)]
    let cum = Geo.cumulative(coords)
    let part = Geo.subpath(coords, cumulative: cum, from: 50, to: 250)
    #expect(part.count == 3)
    #expect(abs(Geo.length(part) - 200) < 0.5)
    #expect(Geo.subpath(coords, cumulative: cum, from: 250, to: 9999).count == 2)
    #expect(Geo.subpath(coords, cumulative: cum, from: 300, to: 300).isEmpty)
}

@Test("jour et nuit d'après le soleil")
func testSun() {
    let f = ISO8601DateFormatter()
    let noonJune = f.date(from: "2026-06-21T11:50:00Z")!       // midi solaire à Paris
    #expect(Sun.elevation(at: paris, date: noonJune) > 60)
    #expect(!Sun.isNight(at: paris, date: noonJune))
    #expect(Sun.isNight(at: paris, date: f.date(from: "2026-12-04T22:00:00Z")!))
    #expect(!Sun.isNight(at: paris, date: f.date(from: "2026-12-04T12:00:00Z")!))
    #expect(Sun.isNight(at: paris, date: f.date(from: "2026-12-04T17:30:00Z")!))   // coucher vers 16:55
}
