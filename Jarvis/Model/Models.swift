import Foundation
import SwiftData

// MARK: - Value types stored as JSON inside models

struct PlannedExercise: Codable, Identifiable, Hashable {
    var id = UUID()
    var exerciseID: String
    var sets: Int
    var repMin: Int
    var repMax: Int
    /// Rest in seconds.
    var rest: Int
    /// When set, the weight is generated at this fraction of 1RM (e.g. 0.65).
    var percent: Double?

    var def: ExerciseDef? { ExerciseLibrary.def(exerciseID) }
    var name: String { def?.name ?? exerciseID }
}

struct LoggedSet: Codable, Hashable {
    var weight: Double
    var reps: Int
    var percent: Double?
    var oneRM: Double { Strength.oneRM(weight: weight, reps: reps) }
}

struct LoggedExercise: Codable, Hashable, Identifiable {
    var id = UUID()
    var exerciseID: String
    var name: String
    var sets: [LoggedSet]
    var bestOneRM: Double { sets.map(\.oneRM).max() ?? 0 }
    var volume: Double { sets.reduce(0) { $0 + $1.weight * Double($1.reps) } }
}

enum JSON {
    static func encode<T: Encodable>(_ v: T) -> Data { (try? JSONEncoder().encode(v)) ?? Data() }
    static func decode<T: Decodable>(_ t: T.Type, _ d: Data) -> T? { try? JSONDecoder().decode(t, from: d) }
}

// MARK: - Enums

enum Goal: String, CaseIterable, Identifiable {
    case muscle, strength, cut, fitness
    var id: String { rawValue }
    var label: String {
        switch self {
        case .muscle: "Prise de muscle"
        case .strength: "Force"
        case .cut: "Sèche"
        case .fitness: "Forme générale"
        }
    }
}

enum Level: String, CaseIterable, Identifiable {
    case beginner, intermediate, advanced
    var id: String { rawValue }
    var label: String {
        switch self {
        case .beginner: "Débutant"
        case .intermediate: "Intermédiaire"
        case .advanced: "Avancé"
        }
    }
}

enum RecordSource: String, CaseIterable {
    case manual, photo, ai, workout
    var label: String {
        switch self {
        case .manual: "Saisi"
        case .photo: "Photo"
        case .ai: "Photo · IA"
        case .workout: "Séance"
        }
    }
}

// MARK: - SwiftData models

@Model final class Profile {
    var name: String = ""
    var goalRaw: String = Goal.muscle.rawValue
    var levelRaw: String = Level.intermediate.rawValue
    var weeklyTarget: Int = 3
    var priorities: [String] = []
    /// Default intensity for generated sets (0.65 = 65 %).
    var defaultPercent: Double = 0.65
    var activeGymID: UUID?
    var onboarded: Bool = false
    var includeLegs: Bool = true
    var healthEnabled: Bool = false
    var createdAt: Date = Date()

    init() {}

    var goal: Goal { Goal(rawValue: goalRaw) ?? .muscle }
    var level: Level { Level(rawValue: levelRaw) ?? .intermediate }
    var priorityGroups: [MuscleGroup] { priorities.compactMap(MuscleGroup.init(rawValue:)) }
}

@Model final class Gym {
    var id: UUID = UUID()
    var name: String = ""
    var chain: String = ""
    var equipmentRaw: [String] = []
    var createdAt: Date = Date()

    init(name: String, chain: String, equipment: Set<Equipment>) {
        self.name = name
        self.chain = chain
        self.equipmentRaw = equipment.map(\.rawValue).sorted()
    }

    var equipment: Set<Equipment> {
        get { Set(equipmentRaw.compactMap(Equipment.init(rawValue:))).union([.bodyweight]) }
        set { equipmentRaw = newValue.map(\.rawValue).sorted() }
    }
}

@Model final class WorkoutTemplate {
    var id: UUID = UUID()
    var name: String = ""
    var subtitle: String = ""
    var symbol: String = "bolt.fill"
    var order: Int = 0
    var isOptional: Bool = false
    var exercisesData: Data = Data()

    init(name: String, subtitle: String, symbol: String, order: Int, isOptional: Bool, exercises: [PlannedExercise]) {
        self.name = name
        self.subtitle = subtitle
        self.symbol = symbol
        self.order = order
        self.isOptional = isOptional
        self.exercisesData = JSON.encode(exercises)
    }

    var exercises: [PlannedExercise] {
        get { JSON.decode([PlannedExercise].self, exercisesData) ?? [] }
        set { exercisesData = JSON.encode(newValue) }
    }

    /// Rough duration: sets × (rest + 40 s of work).
    var estimatedMinutes: Int {
        exercises.reduce(0) { $0 + $1.sets * ($1.rest + 40) } / 60
    }
}

@Model final class WorkoutSession {
    var id: UUID = UUID()
    var date: Date = Date()
    var end: Date = Date()
    var templateID: UUID?
    var name: String = ""
    var isOptional: Bool = false
    var entriesData: Data = Data()
    var avgHeartRate: Double?
    var note: String = ""
    /// Friends who trained on this phone: their sets, per friend.
    var crewData: Data = Data()
    /// Names of everyone who trained with the user (same phone or their own iPhone).
    var partners: [String] = []
    /// Duration the user asked for, in minutes.
    var targetMinutes: Int?
    /// Cardio blocks done during the workout (or the whole cardio session).
    var cardioData: Data = Data()

    init(date: Date, end: Date, templateID: UUID?, name: String, isOptional: Bool, entries: [LoggedExercise]) {
        self.date = date
        self.end = end
        self.templateID = templateID
        self.name = name
        self.isOptional = isOptional
        self.entriesData = JSON.encode(entries)
    }

    var entries: [LoggedExercise] {
        get { JSON.decode([LoggedExercise].self, entriesData) ?? [] }
        set { entriesData = JSON.encode(newValue) }
    }

    var crew: [CrewLog] {
        get { JSON.decode([CrewLog].self, crewData) ?? [] }
        set { crewData = JSON.encode(newValue) }
    }

    var cardio: [LoggedCardio] {
        get { JSON.decode([LoggedCardio].self, cardioData) ?? [] }
        set { cardioData = JSON.encode(newValue) }
    }
    var cardioMinutes: Double { cardio.reduce(0) { $0 + $1.seconds } / 60 }
    var isCardioOnly: Bool { entries.isEmpty && !cardio.isEmpty }

    var volume: Double { entries.reduce(0) { $0 + $1.volume } }
    var setCount: Int { entries.reduce(0) { $0 + $1.sets.count } }
    var duration: TimeInterval { end.timeIntervalSince(date) }
}

@Model final class PersonalRecord {
    var id: UUID = UUID()
    var exerciseID: String = ""
    var exerciseName: String = ""
    var weight: Double = 0
    var reps: Int = 1
    var date: Date = Date()
    var sourceRaw: String = RecordSource.manual.rawValue

    init(exerciseID: String, exerciseName: String, weight: Double, reps: Int, date: Date, source: RecordSource) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.weight = weight
        self.reps = reps
        self.date = date
        self.sourceRaw = source.rawValue
    }

    var oneRM: Double { Strength.oneRM(weight: weight, reps: reps) }
    var source: RecordSource { RecordSource(rawValue: sourceRaw) ?? .manual }
}

@Model final class BodyEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var weight: Double?
    var waist: Double?
    var chest: Double?
    var arm: Double?
    @Attribute(.externalStorage) var photo: Data?

    init(date: Date = Date(), weight: Double? = nil, waist: Double? = nil, chest: Double? = nil, arm: Double? = nil, photo: Data? = nil) {
        self.date = date
        self.weight = weight
        self.waist = waist
        self.chest = chest
        self.arm = arm
        self.photo = photo
    }
}

@Model final class CoachMessage {
    var id: UUID = UUID()
    var date: Date = Date()
    var role: String = "user"
    var text: String = ""

    init(role: String, text: String) {
        self.role = role
        self.text = text
    }
}

/// What a friend lifted during a shared workout on this phone.
struct CrewLog: Codable, Hashable {
    var friendID: UUID
    var name: String
    var entries: [LoggedExercise]
    var cardio: [LoggedCardio] {
        get { JSON.decode([LoggedCardio].self, cardioData) ?? [] }
        set { cardioData = JSON.encode(newValue) }
    }
    var cardioMinutes: Double { cardio.reduce(0) { $0 + $1.seconds } / 60 }
    var isCardioOnly: Bool { entries.isEmpty && !cardio.isEmpty }

    var volume: Double { entries.reduce(0) { $0 + $1.volume } }
    var setCount: Int { entries.reduce(0) { $0 + $1.sets.count } }
}

/// A max a friend entered (so Jarvis can compute their loads from the first workout).
struct FriendRecord: Codable, Hashable, Identifiable {
    var id = UUID()
    var exerciseID: String
    var weight: Double
    var reps: Int
    var date: Date
    var oneRM: Double { Strength.oneRM(weight: weight, reps: reps) }
}

/// A training partner who works out on the user's phone.
@Model final class Friend {
    var id: UUID = UUID()
    var name: String = ""
    var colorIndex: Int = 0
    var createdAt: Date = Date()
    var recordsData: Data = Data()

    init(name: String, colorIndex: Int) {
        self.name = name
        self.colorIndex = colorIndex
    }

    var records: [FriendRecord] {
        get { JSON.decode([FriendRecord].self, recordsData) ?? [] }
        set { recordsData = JSON.encode(newValue) }
    }
}

struct Meal: Codable, Hashable, Identifiable {
    var id = UUID()
    var time: Date
    var name: String
    var protein: Double
    var kcal: Double
}

/// One day of nutrition tracking.
@Model final class NutritionDay {
    var id: UUID = UUID()
    var day: Date = Date()
    var water: Double = 0
    var mealsData: Data = Data()

    init(day: Date) { self.day = Calendar.current.startOfDay(for: day) }

    var meals: [Meal] {
        get { JSON.decode([Meal].self, mealsData) ?? [] }
        set { mealsData = JSON.encode(newValue) }
    }

    var protein: Double { meals.reduce(0) { $0 + $1.protein } }
    var kcal: Double { meals.reduce(0) { $0 + $1.kcal } }
}

enum JarvisSchema {
    static let models: [any PersistentModel.Type] = [
        Profile.self, Gym.self, WorkoutTemplate.self, WorkoutSession.self, PersonalRecord.self, BodyEntry.self, CoachMessage.self,
        Friend.self, NutritionDay.self,
    ]
}
