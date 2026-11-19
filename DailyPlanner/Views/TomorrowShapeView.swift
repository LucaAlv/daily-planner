import SwiftData
import SwiftUI

/// The end of the evening session: after the last day's Finish, the planned
/// day as it now stands before planning it. Its free time against the
/// calendar, the blocks already there (the ones carried by tonight's review
/// marked), and one button into planning. Read-only. Blocks before
/// events: they're what the planning that follows works on.
struct TomorrowShapeView: View {
    let day: Date
    /// "Tomorrow", or "Today" after a morning catch-up.
    let dayName: String
    /// The step's title at the top of the list, where the bar can't show it.
    let stepTitle: StepTitle?
    let onPlan: () -> Void

    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Environment(\.locale) private var locale
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd
    @Query private var dayBlocks: [Block]

    init(day: Date, dayName: String, stepTitle: StepTitle? = nil, onPlan: @escaping () -> Void) {
        self.day = day
        self.dayName = dayName
        self.stepTitle = stepTitle
        self.onPlan = onPlan
        _dayBlocks = Query(filter: Block.onDay(day))
    }

    var body: some View {
        let hours = TimelineHours(start: startHour, end: endHour)
        let events = DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day)
        let blocks = Block.committed(on: day, from: dayBlocks)
        let capacity = DayCapacity(planned: blocks.map(\.plannedMinutes), hours: hours, busy: events.busy)
        List {
            if let stepTitle { stepTitle.section }
            Section {
                overview(capacity: capacity, hours: hours, events: events, blocks: blocks)
            }
            Section("Planned") {
                if blocks.isEmpty {
                    Text("Nothing planned yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(blocks) { block in
                        BlockShapeRow(
                            title: block.todo?.title ?? "",
                            time: block.startMinute.map { range($0, $0 + block.plannedMinutes) } ?? "Anytime",
                            spokenTime: block.startMinute.map { spokenRange($0, $0 + block.plannedMinutes) } ?? "anytime",
                            isCarried: isCarried(block)
                        )
                    }
                }
            }
            if !events.isEmpty {
                Section("Calendar") {
                    ForEach(events.allDay) { event in
                        EventShapeRow(event: event, time: "All-day")
                    }
                    ForEach(events.timed) { timed in
                        EventShapeRow(event: timed.event, time: range(timed.startMinute, timed.endMinute))
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .safeAreaInset(edge: .bottom) { planBar(carried: blocks.filter(isCarried).count) }
    }

    // MARK: Overview

    /// "9h free" over "4h 45m planned · 4h 15m left", and the day drawn as
    /// one strip: calendar above, blocks below, free time empty.
    private func overview(capacity: DayCapacity, hours: TimelineHours, events: DayEvents, blocks: [Block]) -> some View {
        let planned = Estimate.short(minutes: capacity.plannedMinutes)
        let rest = capacity.isOver
            ? "\(Estimate.short(minutes: capacity.overMinutes)) over"
            : "\(Estimate.short(minutes: capacity.freeMinutes - capacity.plannedMinutes)) left"
        return VStack(alignment: .leading, spacing: ReviewStyle.shapeSpacing) {
            VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                Text("\(Estimate.short(minutes: capacity.freeMinutes)) free")
                    .font(ReviewStyle.shapeFigureFont)
                HStack(spacing: 0) {
                    Text("\(planned) planned · ")
                        .foregroundStyle(.secondary)
                    Text(rest)
                        .foregroundStyle(capacity.isOver ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.secondary))
                }
                .font(ReviewStyle.shapeDetailFont)
            }
            DayShapeStrip(
                hours: hours,
                events: events.timed.map { ($0.span, $0.isBusy) },
                blocks: blocks.compactMap { block in block.startMinute.map { $0..<($0 + block.plannedMinutes) } }
            )
        }
        .padding(.vertical, ReviewStyle.lineSpacing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(dayName)")
        .accessibilityValue(
            "\(Estimate.spoken(minutes: capacity.freeMinutes)) free, \(Estimate.spoken(minutes: capacity.plannedMinutes)) planned, "
                + (capacity.isOver
                    ? "\(Estimate.spoken(minutes: capacity.overMinutes)) over"
                    : "\(Estimate.spoken(minutes: capacity.freeMinutes - capacity.plannedMinutes)) left")
        )
    }

    // MARK: Plan bar

    /// "2 carried over", then the way into planning.
    private func planBar(carried: Int) -> some View {
        HStack {
            if carried > 0 {
                Text("\(carried) carried over")
                    .font(ReviewStyle.digestFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Button("Plan \(dayName)", action: onPlan)
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentFill)
                #if os(iOS)
                .controlSize(.large)
                .fixedSize(horizontal: false, vertical: true)
                #else
                .fixedSize()
                #endif
                .keyboardShortcut(.return, modifiers: .command)
                .layoutPriority(1)
        }
        .padding(Spacing.l)
        .background(.bar)
    }

    // MARK: Helpers

    /// A block brought here by a review's Tomorrow: its task has a block an
    /// earlier day closed as moved.
    private func isCarried(_ block: Block) -> Bool {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        return (block.todo?.blocks ?? []).contains {
            $0 !== block && $0.outcome == .moved && calendar.startOfDay(for: $0.day) < start
        }
    }

    private func range(_ start: Int, _ end: Int) -> String {
        "\(TimelineHours.label(forMinute: start, locale: locale)) – \(TimelineHours.label(forMinute: end, locale: locale))"
    }

    private func spokenRange(_ start: Int, _ end: Int) -> String {
        "\(TimelineHours.label(forMinute: start, locale: locale)) to \(TimelineHours.label(forMinute: end, locale: locale))"
    }
}

/// The day as one strip over the timeline's hours: calendar events in the top
/// lane (Free ones fainter), timed blocks in the bottom lane, free time left
/// empty, and hour marks under it. Decorative for VoiceOver; the overview
/// reads the figures.
private struct DayShapeStrip: View {
    let hours: TimelineHours
    let events: [(span: Range<Int>, isBusy: Bool)]
    let blocks: [Range<Int>]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .caption) private var laneHeight = ReviewStyle.shapeLaneHeight

    var body: some View {
        VStack(spacing: Spacing.xs) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
                        .fill(ReviewStyle.shapeTrack(in: colorScheme))
                    ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                        segment(event.span, width: width)
                            .fill(ReviewStyle.shapeEventFill(isBusy: event.isBusy, in: colorScheme))
                            .frame(height: laneHeight)
                            .offset(y: Spacing.half)
                    }
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, span in
                        segment(span, width: width)
                            .fill(BlockLook.fill(.current, in: colorScheme, contrast: contrast))
                            .overlay(alignment: .leading) {
                                segment(span, width: width, barOnly: true).fill(BlockLook.bar(.upcoming))
                            }
                            .frame(height: laneHeight)
                            .offset(y: Spacing.half * 2 + laneHeight)
                    }
                }
            }
            .frame(height: laneHeight * 2 + Spacing.half * 3)
            marks
        }
        .accessibilityHidden(true)
    }

    /// A span's rectangle, placed along the strip; spans outside the hours are
    /// clipped to them.
    private func segment(_ span: Range<Int>, width: CGFloat, barOnly: Bool = false) -> some Shape {
        let total = CGFloat(max(hours.endMinute - hours.startMinute, 1))
        let lower = CGFloat(min(max(span.lowerBound, hours.startMinute), hours.endMinute) - hours.startMinute)
        let upper = CGFloat(min(max(span.upperBound, hours.startMinute), hours.endMinute) - hours.startMinute)
        let x = width * lower / total
        let w = max(width * (upper - lower) / total, upper > lower ? 2 : 0)
        return SegmentShape(x: x, width: barOnly ? min(TimelineStyle.barWidth, w) : w, cornerRadius: Spacing.half)
    }

    /// Every 6 hours over a long day, every 3 over a short one.
    private var marks: some View {
        let step = hours.end - hours.start > 12 ? 6 : 3
        let ticks = Array(stride(from: hours.start, through: hours.end, by: step))
        return GeometryReader { proxy in
            ForEach(ticks, id: \.self) { hour in
                let fraction = CGFloat(hour - hours.start) / CGFloat(max(hours.end - hours.start, 1))
                Text(hour == hours.end ? TimelineHours.endLabel(forHour: hour, locale: locale)
                    : TimelineHours.label(forHour: hour, locale: locale))
                    .font(ReviewStyle.shapeMarkFont)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .alignmentGuide(.leading) { dimension in
                        // Flush with the strip's ends, centred on the hour between.
                        hour == hours.start ? 0 : hour == hours.end ? dimension.width : dimension.width / 2
                    }
                    .frame(width: 0, alignment: .leading)
                    .offset(x: proxy.size.width * fraction)
            }
        }
        .frame(height: markHeight)
    }

    @ScaledMetric(relativeTo: .caption2) private var markHeight: CGFloat = 14
}

private nonisolated struct SegmentShape: Shape {
    let x: CGFloat
    let width: CGFloat
    var cornerRadius: CGFloat = 2

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: x, y: rect.minY, width: width, height: rect.height), cornerRadius: cornerRadius)
    }
}

/// A calendar event in tomorrow's shape: the calendar's dot, the title in
/// secondary (events are quieter than blocks), the time trailing.
private struct EventShapeRow: View {
    let event: CalendarEvent
    let time: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
            Circle()
                .fill(TimelineStyle.eventBar(event.calendarColor))
                .frame(width: ReviewStyle.shapeDotSize, height: ReviewStyle.shapeDotSize)
                .accessibilityHidden(true)
            Text(event.title)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(time)
                .font(ReviewStyle.timeFont)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// A block in tomorrow's shape: the title, its time trailing, and "Carried
/// over" under it when tonight's review brought it.
private struct BlockShapeRow: View {
    let title: String
    let time: String
    let spokenTime: String
    let isCarried: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
            VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                Text(title)
                    .lineLimit(2)
                if isCarried {
                    Text("Carried over")
                        .font(ReviewStyle.hintFont)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(time)
                .font(ReviewStyle.timeFont)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(spokenTime)\(isCarried ? ", carried over" : "")")
    }
}
