import CoreGraphics
import Testing

/// Which taps a lifted block gives on iPhone and iPad.
@Suite("Lift feedback")
struct LiftFeedbackTests {
    typealias Feedback = LiftFeedback<Int>

    /// A 30-minute block lifted for a move, its preview at `start`.
    func moving(
        to start: Int, atLimit: Bool = false, overStrip: Bool = false, autoScrolling: Bool = false
    ) -> Feedback {
        Feedback(
            preview: .init(id: 1, kind: .move, startMinute: start, minutes: 30, isAtLimit: atLimit),
            isAutoScrolling: autoScrolling, isOverStrip: overStrip
        )
    }

    // Value: protects=the taps a drag gave before the strip had one: a firm tap on the lift, a tick per step but none while the grid scrolls, and a rigid tap on reaching a bound, once; fails_when=moving the rules out of the view changes any of them; why_new=they lived in the view, untested; seam=LiftFeedback; no_claim=how a tap feels
    @Test func aLiftTapsForItsStartItsStepsAndItsBound() {
        #expect(moving(to: 540).taps(from: Feedback()) == [.lift])
        #expect(moving(to: 555).taps(from: moving(to: 540)) == [.step])
        #expect(moving(to: 540).taps(from: moving(to: 540)).isEmpty)
        #expect(moving(to: 555, autoScrolling: true).taps(from: moving(to: 540, autoScrolling: true)).isEmpty)
        #expect(moving(to: 555).taps(from: moving(to: 540, autoScrolling: true)).isEmpty)
        #expect(moving(to: 360, atLimit: true).taps(from: moving(to: 360)) == [.limit])
        #expect(moving(to: 360, atLimit: true).taps(from: moving(to: 360, atLimit: true)).isEmpty)
        #expect(Feedback().taps(from: moving(to: 540)).isEmpty)
    }

    // Value: protects=a lifted block entering the Anytime strip gives one tap and leaving it none (#212), also when the same sample steps the hidden preview or stops it at a bound; fails_when=the strip has no tap, leaving taps, or a step or bound tap comes on top; why_new=the strip gave no tap; seam=LiftFeedback; no_claim=that the view plays it
    @Test func enteringTheStripTapsOnceAndLeavingItDoesNot() {
        #expect(moving(to: 360, overStrip: true).taps(from: moving(to: 360)) == [.strip])
        #expect(moving(to: 360, overStrip: true).taps(from: moving(to: 375)) == [.strip])
        #expect(moving(to: 360, atLimit: true, overStrip: true).taps(from: moving(to: 375)) == [.strip])
        #expect(moving(to: 360).taps(from: moving(to: 360, overStrip: true)).isEmpty)
        #expect(moving(to: 375).taps(from: moving(to: 360, overStrip: true)).isEmpty)
        #expect(moving(to: 360, atLimit: true).taps(from: moving(to: 360, atLimit: true, overStrip: true)).isEmpty)
        // Dropped there, or cancelled.
        #expect(Feedback().taps(from: moving(to: 360, overStrip: true)).isEmpty)
    }

    // Value: protects=a finger resting at the strip's edge taps once, not on every wobble across it (#212 with #214), though the hidden preview still steps under it; fails_when=the strip toggles at its edge, or steps tick while it's lit; why_new=the two rules only meet in the view; seam=LiftFeedback fed by LiftPointer; no_claim=that the view feeds it so
    @Test func aFingerRestingAtTheEdgeTapsOnce() {
        // Lifted 100 pt below the visible top at offset 400.
        var pointer = LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
        var last = moving(to: 375)
        var taps: [Feedback.Tap] = []
        for y: CGFloat in [-17, -15, -17, 2, 8, -1, 7, -18] {
            pointer.move(to: 400 + y, offset: 400, visibleHeight: 600)
            pointer.hover(x: 160, strip: LiftToAnytime(reach: 16, width: 320))
            let now = moving(to: y > 5 ? 390 : 375, overStrip: pointer.isOverStrip)
            taps += now.taps(from: last)
            last = now
        }
        #expect(taps == [.strip])
    }
}
