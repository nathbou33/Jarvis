import Foundation

/// Simple daily targets for building muscle, from body weight and goal.
enum NutritionPlan {
    struct Targets {
        let protein: Double
        let kcal: Double
        let water: Double
    }

    static func targets(bodyWeight: Double?, goal: Goal) -> Targets {
        let bw = bodyWeight ?? 75
        // ~33 kcal/kg for an active person, then the goal's adjustment.
        let maintenance = bw * 33
        let kcal: Double = switch goal {
        case .muscle: maintenance + 300
        case .strength: maintenance + 200
        case .cut: maintenance - 450
        case .fitness: maintenance
        }
        let protein = bw * (goal == .cut ? 2.2 : 2.0)
        return Targets(protein: protein.rounded(), kcal: (kcal / 50).rounded() * 50, water: max(2, (bw * 0.035 * 10).rounded() / 10))
    }

    struct Food: Identifiable, Hashable {
        let name: String
        let symbol: String
        let protein: Double
        let kcal: Double
        var id: String { name }
    }

    static let quickFoods: [Food] = [
        Food(name: "Shaker whey", symbol: "takeoutbag.and.cup.and.straw.fill", protein: 25, kcal: 120),
        Food(name: "Poulet 150 g", symbol: "fork.knife", protein: 45, kcal: 250),
        Food(name: "3 œufs", symbol: "oval.portrait.fill", protein: 19, kcal: 215),
        Food(name: "Skyr 150 g", symbol: "cup.and.saucer.fill", protein: 15, kcal: 90),
        Food(name: "Steak haché 5 %", symbol: "flame.fill", protein: 26, kcal: 155),
        Food(name: "Thon (boîte)", symbol: "fish.fill", protein: 26, kcal: 115),
        Food(name: "Riz 200 g cuit", symbol: "circle.grid.3x3.fill", protein: 5, kcal: 260),
        Food(name: "Pâtes 200 g cuites", symbol: "line.3.horizontal", protein: 10, kcal: 310),
        Food(name: "Fromage blanc 200 g", symbol: "drop.fill", protein: 16, kcal: 150),
        Food(name: "Barre protéinée", symbol: "rectangle.fill", protein: 20, kcal: 200),
    ]
}
