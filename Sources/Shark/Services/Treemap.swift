import CoreGraphics

/// Squarified treemap (Bruls, Huizing, van Wijk): tiles whose areas follow their weights and stay close to square.
enum Treemap {
    /// One rectangle per weight, in the same order, filling `rect`. Zero or negative weights get `.zero`.
    static func layout(_ weights: [Double], in rect: CGRect) -> [CGRect] {
        var result = Array(repeating: CGRect.zero, count: weights.count)
        let total = weights.reduce(0) { $0 + max(0, $1) }
        guard total > 0, rect.width > 0, rect.height > 0 else { return result }

        let scale = Double(rect.width * rect.height) / total
        let order = weights.indices.filter { weights[$0] > 0 }.sorted { weights[$0] > weights[$1] }
        var remaining = rect
        var start = 0

        while start < order.count {
            let side = Double(min(remaining.width, remaining.height))
            var end = start + 1
            var rowArea = weights[order[start]] * scale
            while end < order.count {
                let next = weights[order[end]] * scale
                let current = worst(min: weights[order[end - 1]] * scale, max: weights[order[start]] * scale, sum: rowArea, side: side)
                let grown = worst(min: next, max: weights[order[start]] * scale, sum: rowArea + next, side: side)
                guard grown <= current else { break }
                rowArea += next
                end += 1
            }

            // The row runs along the shorter side; the last row takes what is left, so rounding leaves no gap.
            let isLast = end == order.count
            if remaining.width >= remaining.height {
                let width = isLast ? remaining.width : CGFloat(rowArea) / remaining.height
                var y = remaining.minY
                for (n, index) in order[start..<end].enumerated() {
                    let height = n == end - start - 1 ? remaining.maxY - y : CGFloat(weights[index] * scale) / width
                    result[index] = CGRect(x: remaining.minX, y: y, width: width, height: height)
                    y += height
                }
                remaining = CGRect(x: remaining.minX + width, y: remaining.minY, width: remaining.width - width, height: remaining.height)
            } else {
                let height = isLast ? remaining.height : CGFloat(rowArea) / remaining.width
                var x = remaining.minX
                for (n, index) in order[start..<end].enumerated() {
                    let width = n == end - start - 1 ? remaining.maxX - x : CGFloat(weights[index] * scale) / height
                    result[index] = CGRect(x: x, y: remaining.minY, width: width, height: height)
                    x += width
                }
                remaining = CGRect(x: remaining.minX, y: remaining.minY + height, width: remaining.width, height: remaining.height - height)
            }
            start = end
        }
        return result
    }

    /// The worst aspect ratio in a row of tiles with these areas laid along `side`.
    private static func worst(min: Double, max: Double, sum: Double, side: Double) -> Double {
        let side2 = side * side, sum2 = sum * sum
        return Swift.max(side2 * max / sum2, sum2 / (side2 * min))
    }
}
