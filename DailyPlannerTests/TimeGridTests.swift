import Testing

struct TimeGridTests {
    @Test(arguments: [
        (0.0, 0), (7.4, 0), (7.5, 15), (-7.4, 0), (-7.5, -15),
        (22.5, 30), (44.9, 45), (-60.0, -60),
    ])
    func snapsToTheNearestStep(minutes: Double, expected: Int) {
        #expect(TimeGrid.snapped(minutes) == expected)
    }
}
