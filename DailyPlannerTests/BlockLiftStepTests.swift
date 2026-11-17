import Foundation
import Testing

/// 06:00–24:00, the default timeline.
private let day = 360..<1440
private let geometry = TimelineGeometry(hours: .default, pointsPerHour: 60)

/// A held key's lift: `BlockLift.step` and `endSteps`.
struct BlockLiftStepTests {
    typealias Lift = BlockLift<Int>

    func stepped(_ count: Int, kind: Lift.Kind = .move, by direction: Int = 1, start: Int = 540, minutes: Int = 60) -> Lift {
        var lift = Lift()
        for _ in 0..<count {
            let stepped = lift.step(id: 1, kind: kind, by: direction, start: start, minutes: minutes, bounds: day)
            #expect(stepped)
        }
        return lift
    }

    @Test func firstStepLiftsAndSteps() {
        let lift = stepped(1)
        #expect(lift.isStepping)
        #expect(lift.preview == Lift.Preview(id: 1, kind: .move, startMinute: 555, minutes: 60, isAtLimit: false))
    }

    @Test func stepsBuildOnThePreview() {
        #expect(stepped(3).preview?.startMinute == 585)
        #expect(stepped(2, kind: .resize).preview?.minutes == 90)
        #expect(stepped(2, kind: .resize, by: -1).preview?.minutes == 30)
    }

    @Test func aBoundStopsThePreviewAndSetsTheLimit() {
        let lift = stepped(3, start: 1350, minutes: 60)  // 22:30, ends at midnight after two steps
        #expect(lift.preview?.startMinute == 1380)
        #expect(lift.preview?.isAtLimit == true)
        let shortest = stepped(4, kind: .resize, by: -1, minutes: 30)
        #expect(shortest.preview?.minutes == 15)
        #expect(shortest.preview?.isAtLimit == true)
    }

    @Test func endStepsDropsOnceWithTheTotal() {
        var lift = stepped(4)
        #expect(lift.endSteps(id: 1) == Lift.Drop(id: 1, kind: .move, value: 600))
        #expect(lift.preview == nil)
        #expect(lift.endSteps(id: 1) == nil)
    }

    @Test func endStepsBackWhereItStartedDropsNothing() {
        var lift = stepped(1)
        _ = lift.step(id: 1, kind: .move, by: -1, start: 540, minutes: 60, bounds: day)
        #expect(lift.endSteps(id: 1) == nil)
        #expect(lift.preview == nil)
    }

    @Test func refusedWhileADragHoldsTheLift() {
        var lift = Lift()
        _ = lift.begin(id: 1, kind: .move, start: 540, minutes: 60)
        let before = lift
        let stepped = lift.step(id: 1, kind: .move, by: 1, start: 540, minutes: 60, bounds: day)
        #expect(!stepped)
        #expect(lift.endSteps(id: 1) == nil)
        #expect(lift == before)
    }

    @Test func refusedForAnotherBlockOrTheOtherKind() {
        var lift = stepped(1)
        let before = lift
        let other = lift.step(id: 2, kind: .move, by: 1, start: 600, minutes: 30, bounds: day)
        let resize = lift.step(id: 1, kind: .resize, by: 1, start: 540, minutes: 60, bounds: day)
        #expect(!other)
        #expect(!resize)
        #expect(lift.endSteps(id: 2) == nil)
        #expect(lift == before)
    }

    @Test func dragEventsLeaveASteppingLiftAlone() {
        var lift = stepped(2)
        let before = lift
        lift.update(id: 1, translation: 120, geometry: geometry)
        lift.cancel(id: 1)
        lift.cancel()
        #expect(lift.end(id: 1, translation: 120, geometry: geometry) == nil)
        #expect(lift == before)
        let other = lift.begin(id: 2, kind: .move, start: 600, minutes: 30)
        #expect(!other)
    }

    @Test func aDragAfterStepsIsADragAgain() {
        var lift = stepped(1)
        _ = lift.endSteps(id: 1)
        _ = lift.begin(id: 1, kind: .move, start: 555, minutes: 60)
        #expect(!lift.isStepping)
        lift.cancel()
        #expect(lift.preview == nil)
    }

    @Test func releaseStillDropsAStepLiftWhoseBlockLeft() {
        var lift = stepped(1)
        lift.release(unlessAmong: [2])
        #expect(lift.preview == nil)
    }
}
