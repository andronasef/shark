import CoreGraphics
import Testing
@testable import Shark

struct MosaicLayoutTests {
    @Test func fullRowsFillTheWidthAndKeepEveryShape() {
        let aspects: [CGFloat] = [1.5, 0.75, 1, 2, 1.5, 0.66, 1]
        let rows = MosaicLayout.rows(aspects: aspects, width: 600, targetHeight: 150, spacing: 4)

        #expect(rows.flatMap { Array($0.items) } == Array(aspects.indices))
        for row in rows.dropLast() {
            let used = row.items.reduce(0) { $0 + aspects[$1] * row.height } + 4 * CGFloat(row.items.count - 1)
            #expect(abs(used - 600) < 0.001)
            #expect(row.height <= 150)
        }
        #expect(rows.last?.height == 150)
    }

    @Test func extremeShapesAreCapped() {
        #expect(MosaicLayout.clamp(20) == 4)
        #expect(MosaicLayout.clamp(0.01) == 0.25)
        #expect(MosaicLayout.clamp(.nan) == 1)
        #expect(MosaicLayout.rows(aspects: [], width: 600, targetHeight: 150, spacing: 4).isEmpty)
    }

    @Test func upAndDownLandAtTheSamePlaceInTheNextRow() {
        let rows = [0..<3, 3..<5, 5..<9]
        #expect(MosaicLayout.verticalTarget(from: 2, down: true, rows: rows) == 4)   // last of three → last of two
        #expect(MosaicLayout.verticalTarget(from: 3, down: true, rows: rows) == 5)   // first → first
        #expect(MosaicLayout.verticalTarget(from: 4, down: false, rows: rows) == 2)
        #expect(MosaicLayout.verticalTarget(from: 1, down: false, rows: rows) == 1)  // top row stays
        #expect(MosaicLayout.verticalTarget(from: 8, down: true, rows: rows) == 8)   // bottom row stays
    }
}
