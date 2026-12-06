import Foundation
import UIKit
import Vision

/// Recognises the food on a photo on the iPhone itself (Apple's image classifier): free, no internet, no API key.
enum FoodRecognizer {
    struct Result {
        /// Foods found, most likely first.
        var foods: [FoodDB.Food] = []
        /// The photo shows food, even if Titan can't name it.
        var looksLikeFood = false
    }

    static func recognize(_ image: UIImage) async -> Result {
        guard let cg = normalized(image)?.cgImage else { return Result() }
        return await Task.detached(priority: .userInitiated) {
            let request = VNClassifyImageRequest()
            do {
                try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
            } catch {
                return Result()
            }
            let observations = (request.results ?? []).filter { $0.confidence > 0.05 }.sorted { $0.confidence > $1.confidence }
            var out = Result()
            for o in observations.prefix(40) {
                if FoodDB.genericFoodLabels.contains(o.identifier) { out.looksLikeFood = true; continue }
                if let food = FoodDB.match(label: o.identifier) {
                    out.looksLikeFood = true
                    if !out.foods.contains(food), o.confidence > 0.1 || out.foods.isEmpty { out.foods.append(food) }
                }
                if out.foods.count >= 4 { break }
            }
            return out
        }.value
    }

    /// Upright and small (the classifier works on ~300 px anyway).
    private static func normalized(_ image: UIImage) -> UIImage? {
        let side: CGFloat = 800
        let k = min(1, side / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * k, height: image.size.height * k)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
