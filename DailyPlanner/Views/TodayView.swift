import SwiftUI

struct TodayView: View {
    @Environment(DayClock.self) private var clock
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd

    var body: some View {
        DayTimeline(hours: TimelineHours(start: startHour, end: endHour))
            .navigationTitle("Today")
            // The day comes only from `clock.today`, so it rolls over at midnight.
            .navigationSubtitle(clock.today.formatted(date: .complete, time: .omitted))
    }
}

// The subtitle must show Sunday, 29 March 2026 (the EU DST day), proving the
// date comes from `DayClock` and not from the system clock.
#Preview("Fixed day") {
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12))!
    NavigationStack { TodayView() }
        .environment(DayClock(now: { now }))
}
