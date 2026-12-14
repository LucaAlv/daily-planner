import Foundation
import Testing

/// 06:00–24:00 at 60 pt per hour, so one point is one minute.
/// A range ending at midnight, for its end; `TimelineHours.default` runs on to 6:00.
private let geometry = TimelineGeometry(hours: TimelineHours(start: 6, end: 24), pointsPerHour: 60)

struct BlockLiftTests {
    typealias Lift = BlockLift<Int>

    func lifted(_ id: Int = 1, kind: Lift.Kind = .move, start: Int = 540, minutes: Int = 30) -> Lift {
        var lift = Lift()
        let began = lift.begin(id: id, kind: kind, start: start, minutes: minutes)
        #expect(began)
        return lift
    }

    @Test func beginLiftsAtTheStoredTimes() {
        let lift = lifted(start: 550, minutes: 20)
        #expect(lift.preview == Lift.Preview(id: 1, kind: .move, startMinute: 550, minutes: 20, isAtLimit: false))
    }

    @Test func oneBlockLiftsAtATime() {
        var lift = lifted(1)
        let other = lift.begin(id: 2, kind: .move, start: 600, minutes: 30)
        let same = lift.begin(id: 1, kind: .move, start: 600, minutes: 30)
        #expect(!other)
        #expect(!same)
        #expect(lift.liftedID == 1)
    }

    @Test func otherBlocksEventsChangeNothing() {
        var lift = lifted(1)
        let before = lift
        lift.update(id: 2, translation: 60, geometry: geometry)
        lift.cancel(id: 2)
        let drop = lift.end(id: 2, translation: 60, geometry: geometry)
        #expect(drop == nil)
        #expect(lift == before)
    }

    @Test func movesInGridStepsOnceItHasMoved() {
        var lift = lifted()
        lift.update(id: 1, translation: 50, geometry: geometry)
        #expect(lift.preview?.startMinute == 585)
        #expect(lift.preview?.minutes == 30)
        let drop = lift.end(id: 1, translation: 52, geometry: geometry)
        #expect(drop == Lift.Drop(id: 1, kind: .move, value: 585))
        #expect(lift.preview == nil)
    }

    // Value: protects=a hold released in place never counts as moving, so the Timeline's empty Anytime strip doesn't slide in under a still finger and take the block; fails_when=a lift counts as moving before the drag passes moveThreshold, or a resize or a held key's steps count; why_new=the strip waits for a real move (review blocker); seam=BlockLift; no_claim=the strip's drop rule or the view's wiring
    @Test func isMovingOnlyOnceADragsMovePassesTheThreshold() {
        var lift = lifted()
        #expect(!lift.isMoving)
        lift.update(id: 1, translation: 2, geometry: geometry)
        #expect(!lift.isMoving)
        lift.update(id: 1, translation: -3, geometry: geometry)
        #expect(lift.isMoving)
        _ = lift.end(id: 1, translation: -3, geometry: geometry)
        #expect(!lift.isMoving)

        // Value: protects=the next hold on the same timeline isn't moving until its own drag passes the threshold, so the empty strip doesn't slide in under it; fails_when=begin keeps the previous lift's travel (hasMoved); why_new=every other case lifts a fresh BlockLift, but a timeline keeps one for all its lifts; seam=BlockLift (non-test callers: DayTimeline's carriesToAnytime); no_claim=the view's onCarry wiring
        let again = lift.begin(id: 2, kind: .move, start: 600, minutes: 30)
        #expect(again)
        #expect(!lift.isMoving)
        lift.update(id: 2, translation: 2, geometry: geometry)
        #expect(!lift.isMoving)

        var resize = lifted(kind: .resize)
        resize.update(id: 1, translation: 40, geometry: geometry)
        #expect(!resize.isMoving)

        var steps = Lift()
        _ = steps.step(id: 1, kind: .move, by: 1, start: 540, minutes: 30, bounds: 360..<1440)
        _ = steps.step(id: 1, kind: .move, by: 1, start: 540, minutes: 30, bounds: 360..<1440)
        #expect(!steps.isMoving)
    }

    @Test func resizesInGridSteps() {
        var lift = lifted(kind: .resize)
        lift.update(id: 1, translation: 40, geometry: geometry)
        #expect(lift.preview?.startMinute == 540)
        #expect(lift.preview?.minutes == 75)
        #expect(lift.preview?.movingEdge == 615)
        let drop = lift.end(id: 1, translation: 40, geometry: geometry)
        #expect(drop == Lift.Drop(id: 1, kind: .resize, value: 75))
    }

    /// Design D14: a hold released in place writes nothing, even with jitter
    /// that would snap an off-grid block to the grid.
    @Test func jitterBelowTheThresholdDropsNothing() {
        var lift = lifted(start: 550)
        lift.update(id: 1, translation: 2.5, geometry: geometry)
        #expect(lift.preview?.startMinute == 550)
        let drop = lift.end(id: 1, translation: -1, geometry: geometry)
        #expect(drop == nil)
        #expect(lift.preview == nil)
    }

    @Test func movingBackToTheStartDropsNothing() {
        var lift = lifted()
        lift.update(id: 1, translation: 45, geometry: geometry)
        let drop = lift.end(id: 1, translation: 1, geometry: geometry)
        #expect(drop == nil)
    }

    /// Once past the threshold, the grid rule applies even back near zero:
    /// the off-grid block was dragged, so it lands on a line.
    @Test func offGridBlockDraggedBackLandsOnTheGrid() {
        var lift = lifted(start: 550)
        lift.update(id: 1, translation: 30, geometry: geometry)
        let drop = lift.end(id: 1, translation: 1, geometry: geometry)
        #expect(drop == Lift.Drop(id: 1, kind: .move, value: 555))
    }

    @Test func cancelDropsNothing() {
        var lift = lifted()
        lift.update(id: 1, translation: 60, geometry: geometry)
        lift.cancel(id: 1)
        #expect(lift.preview == nil)
        let drop = lift.end(id: 1, translation: 60, geometry: geometry)
        #expect(drop == nil)
    }

    @Test func afterAnEndAnotherBlockCanLift() {
        var lift = lifted(1)
        _ = lift.end(id: 1, translation: 0, geometry: geometry)
        let began = lift.begin(id: 2, kind: .move, start: 600, minutes: 30)
        #expect(began)
    }

    @Test func releaseClearsALiftWhoseBlockLeft() {
        var lift = lifted(1)
        lift.release(unlessAmong: [1, 2])
        #expect(lift.liftedID == 1)
        lift.release(unlessAmong: [2])
        #expect(lift.preview == nil)
    }

    @Test func pushingPastTheRangeEndIsAtTheLimit() {
        var lift = lifted(start: 1380, minutes: 30)
        lift.update(id: 1, translation: 30, geometry: geometry)
        #expect(lift.preview?.startMinute == 1410)
        #expect(lift.preview?.isAtLimit == false)
        lift.update(id: 1, translation: 60, geometry: geometry)
        #expect(lift.preview?.startMinute == 1410)
        #expect(lift.preview?.isAtLimit == true)
    }

    @Test func shrinkingPastTheMinimumIsAtTheLimit() {
        var lift = lifted(kind: .resize, minutes: 60)
        lift.update(id: 1, translation: -45, geometry: geometry)
        #expect(lift.preview?.minutes == 15)
        #expect(lift.preview?.isAtLimit == false)
        lift.update(id: 1, translation: -60, geometry: geometry)
        #expect(lift.preview?.minutes == 15)
        #expect(lift.preview?.isAtLimit == true)
    }

    @Test func wholeDragDropMatchesTheStepwiseOne() {
        #expect(Lift.drop(id: 1, kind: .move, start: 540, minutes: 30, translation: 52, geometry: geometry)
            == Lift.Drop(id: 1, kind: .move, value: 585))
        #expect(Lift.drop(id: 1, kind: .resize, start: 540, minutes: 30, translation: 40, geometry: geometry)
            == Lift.Drop(id: 1, kind: .resize, value: 75))
        #expect(Lift.drop(id: 1, kind: .move, start: 550, minutes: 30, translation: 2, geometry: geometry) == nil)
    }

    @Test func translationScalesWithPointsPerHour() {
        let doubled = TimelineGeometry(hours: TimelineHours(start: 6, end: 24), pointsPerHour: 120)
        #expect(Lift.drop(id: 1, kind: .move, start: 540, minutes: 30, translation: 60, geometry: doubled)
            == Lift.Drop(id: 1, kind: .move, value: 570))
    }
}

struct BlockLiftKindTests {
    let size = CGSize(width: 200, height: 60)

    @Test(arguments: [
        (CGPoint(x: 100, y: 50), BlockLift<Int>.Kind.resize),   // bottom zone
        (CGPoint(x: 100, y: 47), .move),                        // just above it
        (CGPoint(x: 20, y: 55), .move),                         // checkbox column
        (CGPoint(x: 44, y: 55), .resize),                       // first point past it
    ])
    func pressPicksTheDrag(point: CGPoint, expected: BlockLift<Int>.Kind) {
        #expect(BlockLift<Int>.Kind.at(point, in: size, zoneHeight: 12, checkboxWidth: 44) == expected)
    }

    @Test func noZoneMeansMoveOnly() {
        #expect(BlockLift<Int>.Kind.at(CGPoint(x: 100, y: 59), in: size, zoneHeight: 0, checkboxWidth: 44) == .move)
    }
}
