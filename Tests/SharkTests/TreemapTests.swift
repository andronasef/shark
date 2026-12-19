import CoreGraphics
import Testing
@testable import Shark

struct TreemapTests {
    @Test func tilesFillTheAreaInProportionWithoutOverlapping() {
        let weights: [Double] = [6, 6, 4, 3, 2, 2, 1, 0]
        let bounds = CGRect(x: 0, y: 0, width: 600, height: 400)
        let rects = Treemap.layout(weights, in: bounds)

        #expect(rects[7] == .zero)
        let total = weights.reduce(0, +)
        for (rect, weight) in zip(rects, weights) where weight > 0 {
            #expect(abs(rect.width * rect.height - bounds.width * bounds.height * weight / total) < 0.5)
            #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(rect))
        }
        for i in rects.indices where weights[i] > 0 {
            for j in rects.indices where j > i && weights[j] > 0 {
                let overlap = rects[i].intersection(rects[j])
                #expect(overlap.isNull || overlap.width * overlap.height < 0.01)
            }
        }
    }

    @Test func tilesStayReasonablySquare() {
        let rects = Treemap.layout(Array(repeating: 1, count: 16), in: CGRect(x: 0, y: 0, width: 400, height: 400))
        for rect in rects {
            #expect(max(rect.width / rect.height, rect.height / rect.width) < 2.5)
        }
    }

    @Test func nothingToShowGivesEmptyTiles() {
        #expect(Treemap.layout([0, 0], in: CGRect(x: 0, y: 0, width: 10, height: 10)) == [.zero, .zero])
        #expect(Treemap.layout([], in: CGRect(x: 0, y: 0, width: 10, height: 10)).isEmpty)
    }
}
