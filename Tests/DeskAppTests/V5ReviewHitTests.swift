import CoreGraphics
import Testing
import DayCore
@testable import DeskApp

@Suite("V5：花笺命中区")
struct V5ReviewHitTests {
    @Test("六瓣中心分别命中对应指标，花心留白不误触")
    func petalCenters() {
        let side: CGFloat = 224
        // Sample at the 710px renderer's flower size too.
        for renderSide in [side, CGFloat(226)] {
            for metric in ReviewMetric.allCases {
                let offset = ReviewFlowerHitGeometry.offset(for: metric, side: renderSide)
                let center = CGPoint(x: renderSide / 2 + offset.width,
                                     y: renderSide / 2 + offset.height)
                #expect(ReviewFlowerHitGeometry.metric(at: center, side: renderSide) == metric)
            }
            #expect(ReviewFlowerHitGeometry.metric(at: CGPoint(x: renderSide / 2,
                                                               y: renderSide / 2),
                                                    side: renderSide) == nil)
        }
    }

    @Test("正式应用中命中区互不重叠且落在花瓣半径上")
    func nonOverlapping() {
        let side: CGFloat = 224
        let radius = side * 0.288
        let half = side * 0.26 / 2
        let centers = ReviewMetric.allCases.map { metric -> CGPoint in
            let offset = ReviewFlowerHitGeometry.offset(for: metric, side: side)
            return CGPoint(x: side / 2 + offset.width, y: side / 2 + offset.height)
        }
        for center in centers {
            #expect(abs(hypot(center.x - side / 2, center.y - side / 2) - radius) < 0.001)
        }
        for (i, first) in centers.enumerated() {
            for second in centers.dropFirst(i + 1) {
                #expect(hypot(first.x - second.x, first.y - second.y) > half * 2)
            }
        }
    }
}
