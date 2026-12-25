import os
import SwiftData
import SwiftUI

/// Page 4 of the evening session: the planned day as it now stands. A
/// Timeline · List switch, then a large card with either the day's timeline
/// or its blocks listed with their times. The expand button at the card's
/// top right grows it to nearly the whole page. Blocks still move and resize
/// on the card's timeline, as on the Timeline tab; ticks wait for the day.
struct PlanResultPage: View {
    let day: CalendarDay
    let onOpen: (Block) -> Void

    enum Mode: String, CaseIterable, Identifiable {
        case timeline = "Timeline"
        case list = "List"
        var id: Self { self }
    }

    @Environment(DayClock.self) private var clock
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager
    /// The window's alert, for a block edit or an undo that fails to save.
    @Environment(\.saveFailures) private var failures
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(WorkingHours.startKey) private var workStartHour = WorkingHours.defaultStart
    @AppStorage(WorkingHours.endKey) private var workEndHour = WorkingHours.defaultEnd
    @AppStorage("planResultMode") private var mode = Mode.timeline
    @State private var isExpanded = false

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    var body: some View {
        BlockQuery(Block.onDay(day)) { dayBlocks in
            content(dayBlocks)
        }
    }

    private func content(_ dayBlocks: [Block]) -> some View {
        let settings = TimelineHours.day(startingAt: startHour)
        let dayEvents = DayEvents(events: calendarEvents?.events(on: day, hours: settings) ?? [], on: day, hours: settings)
        let committed = Block.committed(on: day, from: dayBlocks)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            if !isExpanded {
                Picker("Show", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                // Every minute, as Plan's bar: on today free time counts from now.
                TimelineView(.everyMinute) { _ in
                    // As Plan's bar counts it, so the two agree on today.
                    let capacity = Block.capacity(
                        on: day, from: dayBlocks, today: clock.today, now: clock.currentDate, timeline: settings,
                        working: WorkingHours(start: workStartHour, end: workEndHour), busy: dayEvents.busy
                    )
                    Text(summary(committed: committed, capacity: capacity))
                        .font(PlanStyle.capacityFont)
                        .foregroundStyle(capacity.isOver ? AnyShapeStyle(PlanStyle.overColor) : AnyShapeStyle(.secondary))
                }
                .transition(.opacity)
            }
            card(dayBlocks: dayBlocks, settings: settings, events: dayEvents)
        }
        .padding(.horizontal, isExpanded ? Spacing.s : Spacing.l)
        .padding(.vertical, isExpanded ? Spacing.s : Spacing.m)
        .background(PlanResultStyle.pageBackground)
        .animation(Motion.settle(reduceMotion: reduceMotion), value: isExpanded)
    }

    /// "4 blocks · 4h 45m planned · 9h free".
    private func summary(committed: [Block], capacity: DayCapacity) -> String {
        let count = committed.count
        if count == 0 { return "Nothing planned yet" }
        return "\(count) \(count == 1 ? "block" : "blocks") · \(capacity.label)"
    }

    private func card(dayBlocks: [Block], settings: TimelineHours, events: DayEvents) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                let title = DayTitle(day: day, today: clock.today)
                VStack(alignment: .leading, spacing: Spacing.half) {
                    Text(title.title).font(TypeScale.heading)
                    Text(title.subtitle).font(TypeScale.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Button(
                    isExpanded ? "Collapse" : "Expand",
                    systemImage: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
                ) {
                    isExpanded.toggle()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .frame(minWidth: 44, minHeight: 44)
            }
            .padding(.leading, Spacing.l)
            .padding(.trailing, Spacing.s)
            .padding(.vertical, Spacing.xs)
            Divider()
            switch mode {
            case .timeline: timeline(dayBlocks: dayBlocks, settings: settings, events: events)
            case .list: list(dayBlocks: dayBlocks)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background, in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.separator) }
    }

    // MARK: Timeline

    private func timeline(dayBlocks: [Block], settings: TimelineHours, events: DayEvents) -> some View {
        let blocks = Block.timeline(on: day, from: dayBlocks)
        let anytime = Block.anytime(on: day, from: dayBlocks, openFirst: true)
        let editing = BlockEditing(
            context: modelContext, undoManager: undoManager, failures: failures, reduceMotion: reduceMotion,
            logger: Self.logger
        )
        return VStack(spacing: 0) {
            if !events.allDay.isEmpty || !anytime.isEmpty {
                VStack(spacing: 0) {
                    if !events.allDay.isEmpty { AllDayEventsRow(events: events.allDay, opensEvents: true) }
                    if !anytime.isEmpty {
                        AnytimeStrip(blocks: anytime, actions: AnytimeStrip.Actions(open: onOpen))
                    }
                }
                .background(.bar)
                .overlay(alignment: .bottom) { Divider() }
            }
            DayTimeline(
                day: day, hours: settings.widened(toFit: blocks.compactMap(\.minuteSpan)), settings: settings,
                blocks: blocks, events: events.timed,
                nowMinute: day == clock.today
                    ? TimelineGeometry.minute(of: clock.currentDate, on: clock.today) : nil,
                onMove: editing.move, onResize: editing.resize, onOpen: onOpen,
                opensEvents: true, showsNowButton: false
            )
        }
    }

    // MARK: List

    private func list(dayBlocks: [Block]) -> some View {
        let blocks = Block.timeline(on: day, from: dayBlocks)
        let anytime = Block.anytime(on: day, from: dayBlocks, openFirst: true)
        return List {
            if blocks.isEmpty, anytime.isEmpty {
                Text("Nothing planned yet")
                    .foregroundStyle(.secondary)
            }
            if !blocks.isEmpty {
                Section {
                    ForEach(blocks) { block in row(block, time: timeRange(block)) }
                }
            }
            if !anytime.isEmpty {
                Section("Anytime") {
                    ForEach(anytime) { block in row(block, time: Estimate.short(minutes: block.plannedMinutes)) }
                }
            }
        }
        .listStyle(.plain)
    }

    /// The title over its time, as in Calendar's list.
    private func row(_ block: Block, time: String) -> some View {
        Button {
            onOpen(block)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.half) {
                Text(block.todo?.title ?? "")
                    .foregroundStyle(block.isOpen ? .primary : .secondary)
                Text(BlockText.listTime(time, leftover: block.isLeftover))
                    .font(TypeScale.time)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// "9:00 – 10:30".
    private func timeRange(_ block: Block) -> String {
        guard let start = block.startMinute, let end = block.endMinute else { return "" }
        return "\(TimelineHours.label(forMinute: start)) – \(TimelineHours.label(forMinute: end))"
    }
}

enum PlanResultStyle {
    /// The grouped canvas the card sits on.
    #if os(iOS)
    static let pageBackground = Color(uiColor: .systemGroupedBackground)
    #else
    static let pageBackground = Color(nsColor: .windowBackgroundColor)
    #endif
}
