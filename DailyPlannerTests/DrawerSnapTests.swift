import CoreGraphics
import Testing

/// Peek, medium and large.
private let heights: [CGFloat] = [56, 400, 760]

struct DrawerSnapTests {
    @Test(arguments: [0.0, 40.0, -40.0])
    func smallDragReturnsToTheCurrentHeight(translation: CGFloat) {
        #expect(DrawerSnap.resting(current: 400, predictedEndTranslation: translation, heights: heights) == 400)
    }

    @Test func crossingHalfTheGapMovesOneHeight() {
        // Medium to large is 360 points: up 181 crosses half, up 179 doesn't.
        #expect(DrawerSnap.resting(current: 400, predictedEndTranslation: -181, heights: heights) == 760)
        #expect(DrawerSnap.resting(current: 400, predictedEndTranslation: -179, heights: heights) == 400)
        // Down from medium to peek.
        #expect(DrawerSnap.resting(current: 400, predictedEndTranslation: 200, heights: heights) == 56)
    }

    @Test func fastFlickCanSkipAHeight() {
        #expect(DrawerSnap.resting(current: 56, predictedEndTranslation: -650, heights: heights) == 760)
        #expect(DrawerSnap.resting(current: 760, predictedEndTranslation: 650, heights: heights) == 56)
    }

    @Test func clampedToTheLowestAndHighest() {
        #expect(DrawerSnap.resting(current: 760, predictedEndTranslation: -500, heights: heights) == 760)
        #expect(DrawerSnap.resting(current: 56, predictedEndTranslation: 500, heights: heights) == 56)
    }

    @Test func tieGoesToTheHeightNearerTheStart() {
        // Exactly halfway between medium and large.
        #expect(DrawerSnap.resting(current: 400, predictedEndTranslation: -180, heights: heights) == 400)
        #expect(DrawerSnap.resting(current: 760, predictedEndTranslation: 180, heights: heights) == 760)
    }

    @Test func orderOfHeightsDoesntMatter() {
        #expect(DrawerSnap.resting(current: 400, predictedEndTranslation: -300, heights: heights.reversed()) == 760)
    }

    @Test func noHeightsKeepsTheCurrentHeight() {
        #expect(DrawerSnap.resting(current: 300, predictedEndTranslation: -100, heights: []) == 300)
    }
}
