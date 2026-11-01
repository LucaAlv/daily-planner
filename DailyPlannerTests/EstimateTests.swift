import Testing

struct EstimateFormatTests {
    @Test(arguments: [
        (15, "15m"), (45, "45m"), (60, "1h"), (61, "1h 1m"), (90, "1h 30m"),
        (120, "2h"), (750, "12h 30m"), (0, "0m"),
    ])
    func short(minutes: Int, expected: String) {
        #expect(Estimate.short(minutes: minutes) == expected)
    }

    @Test(arguments: [
        (15, "15 minutes"), (60, "1 hour"), (61, "1 hour 1 minute"), (150, "2 hours 30 minutes"),
    ])
    func spoken(minutes: Int, expected: String) {
        #expect(Estimate.spoken(minutes: minutes) == expected)
    }

    @Test func presetsSitOnTheStepGridInsideTheRange() {
        for preset in Estimate.presets {
            #expect(Estimate.range.contains(preset))
            #expect(preset % Estimate.step == 0)
        }
        #expect(!Estimate.presets.contains(Estimate.customDefault))
    }
}

struct EstimateChoiceTests {
    @Test(arguments: [
        (EstimateChoice.none, 30, EstimateChoice.preset(30)),
        (.preset(30), 30, .none),
        (.preset(30), 60, .preset(60)),
        // Same minutes, but Custom isn't that preset, so it selects rather than clears.
        (.custom(60), 60, .preset(60)),
    ])
    func tappingPreset(from choice: EstimateChoice, preset: Int, expected: EstimateChoice) {
        #expect(choice.tapping(preset: preset) == expected)
    }

    @Test(arguments: [
        (EstimateChoice.none, EstimateChoice.custom(45)),
        (.preset(60), .custom(60)),
        (.custom(60), .none),
    ])
    func tappingCustom(from choice: EstimateChoice, expected: EstimateChoice) {
        #expect(choice.tappingCustom() == expected)
    }

    @Test(arguments: [(60, 60), (5, 15), (800, 720)])
    func settingCustomClampsToRange(minutes: Int, expected: Int) {
        #expect(EstimateChoice.custom(45).settingCustom(minutes) == .custom(expected))
    }

    @Test(arguments: [EstimateChoice.none, .preset(30)])
    func settingCustomOnlyAppliesToCustom(choice: EstimateChoice) {
        #expect(choice.settingCustom(60) == choice)
    }

    @Test func minutes() {
        #expect(EstimateChoice.none.minutes == nil)
        #expect(EstimateChoice.preset(30).minutes == 30)
        #expect(EstimateChoice.custom(75).minutes == 75)
        #expect(EstimateChoice.preset(30).customMinutes == nil)
        #expect(EstimateChoice.custom(75).customMinutes == 75)
    }
}

struct EstimateChoiceFromStoredTests {
    @Test(arguments: [
        (nil, EstimateChoice.none), (0, .none), (-15, .none),
        (30, .preset(30)), (45, .custom(45)),
        // Outside `Estimate.range`: shown as stored, so opening a todo can't rewrite it.
        (750, .custom(750)), (5, .custom(5)),
    ] as [(Int?, EstimateChoice)])
    func choice(minutes: Int?, expected: EstimateChoice) {
        let choice = EstimateChoice(minutes: minutes)
        #expect(choice == expected)
        #expect(choice.minutes == (minutes.flatMap { $0 > 0 ? $0 : nil }))
    }
}
