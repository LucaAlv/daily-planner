import Testing

struct TimeGridTests {
    @Test(arguments: [
        (0.0, 0), (7.4, 0), (7.5, 15), (-7.4, 0), (-7.5, -15),
        (22.5, 30), (44.9, 45), (-60.0, -60),
    ])
    func snapsToTheNearestStep(minutes: Double, expected: Int) {
        #expect(TimeGrid.snapped(minutes) == expected)
    }

    @Test func nanSnapsToZero() {
        #expect(TimeGrid.snapped(.nan) == 0)
    }

    @Test func hugeAndInfiniteValuesSaturateInsteadOfTrapping() {
        let high = TimeGrid.snapped(.infinity)
        #expect(high > 24 * 60 && high.isMultiple(of: TimeGrid.step))
        #expect(TimeGrid.snapped(1e30) == high)
        #expect(TimeGrid.snapped(-.infinity) == -high)
        #expect(TimeGrid.snapped(-1e30) == -high)
    }
}
