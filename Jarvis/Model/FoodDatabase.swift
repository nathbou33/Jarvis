import Foundation

/// Foods Titan knows without internet: what the photo recognition can find, and what the search proposes.
/// Values are for one usual French portion (the user picks ½, 1, 1½ or 2 portions).
enum FoodDB {
    struct Food: Identifiable, Hashable {
        let id: String
        let name: String
        let portion: String
        let protein: Double
        let kcal: Double
        let symbol: String
        /// Fragments of the photo classifier's labels ("fried_chicken", "spaghetti"…) that mean this food.
        let keys: [String]
    }

    private static func f(_ id: String, _ name: String, _ portion: String, _ protein: Double, _ kcal: Double, _ symbol: String, _ keys: [String] = []) -> Food {
        Food(id: id, name: name, portion: portion, protein: protein, kcal: kcal, symbol: symbol, keys: keys)
    }

    static let all: [Food] = [
        // Plates
        f("chickenRice", "Poulet riz légumes", "1 assiette", 48, 620, "fork.knife"),
        f("bolognese", "Pâtes bolognaise", "1 assiette", 32, 680, "fork.knife"),
        f("steakFries", "Steak frites", "1 assiette", 42, 850, "fork.knife"),
        f("salmonBowl", "Bowl saumon riz avocat", "1 bowl", 35, 700, "fork.knife"),
        f("couscous", "Couscous", "1 assiette", 32, 720, "fork.knife", ["couscous"]),
        f("curry", "Curry avec riz", "1 assiette", 30, 680, "fork.knife", ["curry"]),
        f("lasagna", "Lasagnes", "1 part", 30, 600, "fork.knife", ["lasagna", "lasagne"]),
        f("quiche", "Quiche", "1 part", 12, 450, "fork.knife", ["quiche"]),
        f("paella", "Paella", "1 assiette", 30, 650, "fork.knife", ["paella", "jambalaya"]),
        f("friedRice", "Riz cantonais", "1 assiette", 14, 520, "fork.knife", ["fried_rice"]),
        f("noodles", "Nouilles sautées / ramen", "1 bol", 18, 560, "fork.knife", ["ramen", "noodle", "pho", "pad_thai", "stir_fry", "lo_mein", "chow_mein"]),
        f("dumplings", "Raviolis vapeur / gyozas", "8 pièces", 16, 350, "fork.knife", ["dumpling", "gyoza", "dim_sum", "wonton"]),
        // Fast food
        f("pizza", "Pizza", "1 pizza", 40, 900, "circle.circle", ["pizza", "calzone"]),
        f("burger", "Burger", "1 burger", 28, 550, "takeoutbag.and.cup.and.straw.fill", ["hamburger", "cheeseburger", "burger"]),
        f("fries", "Frites", "1 portion moyenne", 4, 340, "takeoutbag.and.cup.and.straw.fill", ["french_fries", "fries", "chips_fries"]),
        f("kebab", "Kebab", "1 sandwich", 35, 800, "takeoutbag.and.cup.and.straw.fill", ["kebab", "shawarma", "gyro", "doner", "falafel"]),
        f("tacos", "Tacos / burrito", "1", 30, 750, "takeoutbag.and.cup.and.straw.fill", ["burrito", "taco", "quesadilla", "wrap", "enchilada", "nachos"]),
        f("sandwich", "Sandwich jambon-beurre", "1 sandwich", 20, 450, "takeoutbag.and.cup.and.straw.fill", ["sandwich", "sub", "panini", "club_sandwich"]),
        f("hotdog", "Hot-dog", "1", 12, 300, "takeoutbag.and.cup.and.straw.fill", ["hotdog", "hot_dog"]),
        f("nuggets", "Poulet frit / nuggets", "1 portion", 28, 500, "takeoutbag.and.cup.and.straw.fill", ["fried_chicken", "nugget", "chicken_wings", "wings"]),
        f("sushi", "Sushis / makis", "12 pièces", 20, 450, "fish.fill", ["sushi", "sashimi", "maki", "onigiri"]),
        // Protein
        f("chicken", "Poulet", "150 g", 45, 250, "bird.fill", ["chicken", "poultry", "turkey", "drumstick"]),
        f("steak", "Steak de bœuf", "150 g", 40, 300, "flame.fill", ["steak", "beef", "meat", "roast", "barbecue", "ribs", "brisket", "veal", "lamb", "pork"]),
        f("mince", "Steak haché 5 %", "1 steak (125 g)", 26, 155, "flame.fill", ["meatball", "patty"]),
        f("sausage", "Saucisses", "2 saucisses", 16, 380, "flame.fill", ["sausage", "bratwurst", "chorizo", "salami"]),
        f("ham", "Jambon", "2 tranches", 18, 110, "flame.fill", ["ham", "prosciutto"]),
        f("bacon", "Bacon / lardons", "4 tranches", 12, 180, "flame.fill", ["bacon"]),
        f("fish", "Poisson blanc", "150 g", 33, 160, "fish.fill", ["fish", "cod", "tilapia", "fish_and_chips"]),
        f("salmon", "Saumon", "150 g", 30, 310, "fish.fill", ["salmon", "trout"]),
        f("tuna", "Thon (boîte)", "1 boîte", 26, 115, "fish.fill", ["tuna"]),
        f("shrimp", "Crevettes / fruits de mer", "150 g", 30, 150, "fish.fill", ["shrimp", "prawn", "seafood", "lobster", "crab", "mussel", "oyster", "scallop", "calamari", "squid"]),
        f("eggs", "Œufs", "3 œufs", 19, 215, "oval.portrait.fill", ["egg", "eggs", "boiled_egg", "fried_egg", "scrambled_eggs", "eggs_benedict"]),
        f("omelet", "Omelette", "3 œufs", 20, 300, "oval.portrait.fill", ["omelet", "omelette", "frittata"]),
        f("tofu", "Tofu", "150 g", 20, 180, "square.fill", ["tofu"]),
        f("legumes", "Lentilles / pois chiches", "200 g cuits", 18, 230, "circle.grid.2x2.fill", ["lentil", "bean", "chickpea", "hummus", "beans"]),
        f("whey", "Shaker whey", "1 dose", 25, 120, "takeoutbag.and.cup.and.straw.fill"),
        f("proteinBar", "Barre protéinée", "1 barre", 20, 200, "rectangle.fill"),
        // Dairy
        f("skyr", "Skyr / yaourt", "1 pot (150 g)", 15, 90, "cup.and.saucer.fill", ["yogurt", "yoghurt", "skyr"]),
        f("fromageBlanc", "Fromage blanc", "200 g", 16, 150, "cup.and.saucer.fill"),
        f("cheese", "Fromage", "40 g", 9, 160, "triangle.fill", ["cheese", "mozzarella", "camembert", "brie", "parmesan"]),
        f("milk", "Lait", "1 verre (25 cl)", 8, 120, "drop.fill", ["milk"]),
        f("milkshake", "Milkshake", "1 grand verre", 10, 450, "cup.and.saucer.fill", ["milkshake", "shake"]),
        // Starches
        f("pasta", "Pâtes", "250 g cuites", 13, 390, "line.3.horizontal", ["pasta", "spaghetti", "macaroni", "penne", "ravioli", "tortellini", "fettuccine", "carbonara", "gnocchi"]),
        f("rice", "Riz", "200 g cuit", 5, 260, "circle.grid.3x3.fill", ["rice", "risotto", "biryani"]),
        f("potatoes", "Pommes de terre", "200 g", 4, 170, "circle.fill", ["potato", "mashed_potatoes", "baked_potato", "hash_brown"]),
        f("bread", "Pain", "¼ de baguette", 6, 180, "rectangle.roundedtop.fill", ["bread", "baguette", "toast", "loaf", "bun", "bagel", "pita", "naan"]),
        f("cereal", "Céréales + lait", "1 bol", 10, 350, "circle.grid.2x2", ["cereal", "granola", "muesli", "cornflakes"]),
        f("oats", "Flocons d'avoine", "80 g", 11, 300, "circle.grid.2x2", ["oatmeal", "porridge", "oat"]),
        f("pancakes", "Crêpes / pancakes", "3", 10, 400, "circle.fill", ["pancake", "crepe", "waffle", "french_toast"]),
        // Vegetables & fruit
        f("salad", "Salade composée", "1 assiette", 15, 380, "leaf.fill", ["salad", "caesar_salad", "coleslaw", "poke"]),
        f("vegetables", "Légumes", "1 portion", 3, 70, "leaf.fill", ["vegetable", "broccoli", "carrot", "green_bean", "zucchini", "spinach", "pea", "cauliflower", "asparagus", "lettuce", "cabbage", "tomato", "cucumber", "pepper", "mushroom", "eggplant", "corn"]),
        f("soup", "Soupe / velouté", "1 bol", 5, 160, "cup.and.saucer.fill", ["soup", "broth", "chowder", "gazpacho"]),
        f("avocado", "Avocat", "1 avocat", 3, 240, "leaf.fill", ["avocado", "guacamole"]),
        f("banana", "Banane", "1", 1, 105, "leaf.fill", ["banana"]),
        f("apple", "Pomme", "1", 0, 95, "applelogo", ["apple"]),
        f("orange", "Orange / agrume", "1", 1, 65, "circle.fill", ["orange", "citrus", "mandarin", "clementine", "grapefruit"]),
        f("berries", "Fruits rouges", "1 bol", 1, 60, "circle.fill", ["strawberry", "raspberry", "blueberry", "berry", "cherry"]),
        f("fruit", "Fruits", "1 portion", 1, 90, "circle.fill", ["fruit", "grape", "melon", "watermelon", "pineapple", "mango", "kiwi", "peach", "pear", "plum", "apricot"]),
        f("nuts", "Fruits secs / amandes", "30 g", 6, 180, "circle.grid.2x2", ["nut", "almond", "peanut", "cashew", "walnut", "pistachio"]),
        // Sweets
        f("cake", "Part de gâteau / tarte", "1 part", 4, 400, "birthday.cake.fill", ["cake", "cheesecake", "pie", "apple_pie", "tart", "brownie", "tiramisu", "pastry"]),
        f("croissant", "Croissant / viennoiserie", "1", 5, 250, "moon.fill", ["croissant", "danish", "pain_au_chocolat"]),
        f("cookie", "Cookies / biscuits", "2", 3, 200, "circle.fill", ["cookie", "biscuit", "macaron"]),
        f("donut", "Donut", "1", 4, 280, "circle.circle", ["donut", "doughnut"]),
        f("muffin", "Muffin", "1", 5, 400, "birthday.cake.fill", ["muffin", "cupcake"]),
        f("iceCream", "Glace", "2 boules", 4, 250, "snowflake", ["ice_cream", "gelato", "sorbet", "frozen_yogurt", "sundae"]),
        f("chocolate", "Chocolat / bonbons", "4 carrés", 2, 220, "square.grid.2x2.fill", ["chocolate", "candy", "sweets", "praline"]),
        f("chips", "Chips", "1 sachet (45 g)", 3, 240, "takeoutbag.and.cup.and.straw.fill", ["potato_chips", "crisps", "tortilla_chips", "popcorn", "pretzel"]),
        // Drinks
        f("juice", "Jus / smoothie", "1 verre", 2, 150, "takeoutbag.and.cup.and.straw.fill", ["juice", "orange_juice", "smoothie", "lemonade"]),
        f("soda", "Soda", "1 canette", 0, 140, "takeoutbag.and.cup.and.straw.fill", ["soda", "cola", "soft_drink"]),
        f("beer", "Bière", "1 demi (25 cl)", 1, 110, "mug.fill", ["beer"]),
        f("wine", "Vin", "1 verre", 0, 125, "wineglass.fill", ["wine"]),
        f("coffeeMilk", "Café au lait / cappuccino", "1 tasse", 6, 120, "cup.and.saucer.fill", ["cappuccino", "latte", "coffee"]),
    ]

    /// Labels that only say "there is food" without telling which.
    static let genericFoodLabels: Set<String> = ["food", "dish", "meal", "plate", "dinner", "lunch", "breakfast", "cuisine", "dessert",
                                                 "baked_goods", "fast_food", "snack", "produce", "tableware", "bowl", "drink", "beverage"]

    /// Common plates proposed when the photo shows food that Titan can't name.
    static let suggestions = ["chickenRice", "bolognese", "steakFries", "salmonBowl", "salad", "pizza", "burger", "sandwich"]

    static func food(_ id: String) -> Food? { all.first { $0.id == id } }

    /// The food a classifier label stands for ("fried_chicken" → nuggets, before "chicken" → chicken).
    static func match(label: String) -> Food? {
        let l = label.lowercased().replacingOccurrences(of: " ", with: "_")
        let words = Set(l.split(separator: "_").map(String.init))
        var best: (Food, Int)?
        for food in all {
            for key in food.keys {
                let hit = l == key || (key.contains("_") ? l.contains(key) : (words.contains(key) || words.contains(key + "s") || words.contains(key + "es")))
                if hit {
                    // The longest key wins: "fried_chicken" beats "chicken".
                    let score = l == key ? 1000 : key.count
                    if best == nil || score > best!.1 { best = (food, score) }
                }
            }
        }
        return best?.0
    }

    /// Search by name, accents ignored.
    static func search(_ text: String) -> [Food] {
        let q = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
        guard !q.isEmpty else { return all }
        return all.filter { $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR")).contains(q) || $0.keys.contains { $0.contains(q) } }
    }
}
