import SwiftUI

/// A calendar event's details, read-only: title, when, calendar, location,
/// link and notes with their links detected, so a meeting link in an
/// invitation is one click away.
///
/// Both platforms use it. The Mac has no `EventKitUI`, and iOS's
/// `EKEventViewController` offers Delete Event and changeable Calendar and
/// Alert pickers even with `allowsEditing = false`, against the usage
/// string's "It never changes your calendars".
struct EventDetailsView: View {
    let event: CalendarEvent

    /// Notes taller than this scroll.
    private static let notesMaxHeight: CGFloat = 240

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(event.title)
                    .font(TypeScale.heading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Self.when(event))
                    .font(TypeScale.subhead)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .textSelection(.enabled)

            VStack(alignment: .leading, spacing: Spacing.s) {
                Label {
                    Text(event.calendarTitle)
                } icon: {
                    Circle()
                        .fill(TimelineStyle.eventBar(event.calendarColor))
                        .frame(width: 10, height: 10)
                }
                if let location = event.location {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .textSelection(.enabled)
                }
                if let url = event.url {
                    if EventLinks.isOpenable(url) {
                        Link(destination: url) {
                            Label(url.absoluteString, systemImage: "link")
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    } else {
                        // Any other scheme only shows, to be copied, in
                        // secondary text so it doesn't read as a link.
                        Label(url.absoluteString, systemImage: "link")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .font(TypeScale.subhead)

            if let notes = event.notes {
                Divider()
                let text = Text(EventLinks.attributed(notes))
                    .font(TypeScale.subhead)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                // Short notes size the view; long ones scroll in the cap.
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView(.vertical) { text }
                }
                .frame(maxHeight: Self.notesMaxHeight)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Today, 13:30 – 14:30", "Today, all day", or a range for an event
    /// over several days.
    static func when(_ event: CalendarEvent, calendar: Calendar = .current) -> String {
        func day(_ date: Date) -> String {
            if calendar.isDateInToday(date) { return "Today" }
            if calendar.isDateInTomorrow(date) { return "Tomorrow" }
            if calendar.isDateInYesterday(date) { return "Yesterday" }
            return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
        func time(_ date: Date) -> String {
            date.formatted(date: .omitted, time: .shortened)
        }
        if event.isAllDay {
            let days = event.allDayDays(calendar: calendar)
            return days.count == 1
                ? "\(day(days.first)), all day"
                : "\(day(days.first)) – \(day(days.last)), all day"
        }
        if calendar.isDate(event.start, inSameDayAs: event.end) {
            return "\(day(event.start)), \(time(event.start)) – \(time(event.end))"
        }
        return "\(day(event.start)), \(time(event.start)) – \(day(event.end)), \(time(event.end))"
    }
}

// MARK: - Opening

/// Opens `event` read-only on a tap or click, and as a VoiceOver button.
///
/// The popover anchors to the event; on iPhone it adapts to a sheet. An event
/// that goes away (deleted, moved, midnight) takes its popover with it,
/// because the view goes away.
private struct EventOpening: ViewModifier {
    let event: CalendarEvent

    @State private var isPresented = false
    #if os(iOS)
    /// The details' height and the bar and safe area around them, measured,
    /// so the sheet (and the iPad's popover) is as tall as what it shows.
    @State private var contentHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0
    #endif

    func body(content: Content) -> some View {
        content
            .contentShape(TimelineStyle.shape)
            .onTapGesture { isPresented = true }
            .accessibilityAction { isPresented = true }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Shows the event's details")
            .popover(isPresented: $isPresented, arrowEdge: arrowEdge) { details }
    }

    #if os(iOS)
    /// Nil until the details have been measured.
    private var fittedHeight: CGFloat? {
        contentHeight > 0 ? (contentHeight + chromeHeight).rounded(.up) : nil
    }
    #endif

    private var arrowEdge: Edge {
        #if os(macOS)
        .trailing
        #else
        .top
        #endif
    }

    @ViewBuilder
    private var details: some View {
        #if os(iOS)
        NavigationStack {
            ScrollView {
                EventDetailsView(event: event)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: {
                chromeHeight = $0
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { isPresented = false }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        // The popover's size on iPad.
        .frame(idealWidth: 375, idealHeight: fittedHeight ?? 420)
        .presentationCompactAdaptation(.sheet)
        // As tall as the details: three lines don't get half the screen.
        // Long notes scroll inside their own cap (`notesMaxHeight`), so the
        // fitted height stays well short of the screen.
        .presentationDetents(fittedHeight.map { [.height($0)] } ?? [.medium])
        #else
        EventDetailsView(event: event)
            .frame(width: 300)
        #endif
    }
}

extension View {
    /// Opens `event` read-only when `isEnabled`; otherwise adds nothing.
    @ViewBuilder
    func opensEvent(_ event: CalendarEvent, isEnabled: Bool) -> some View {
        if isEnabled {
            modifier(EventOpening(event: event))
        } else {
            self
        }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Details") {
    EventDetailsView(event: SampleEvents.designReview(on: .now, start: 13 * 60 + 30))
        .frame(width: 300)
}

#Preview("All day") {
    EventDetailsView(event: SampleEvents.allDayEvent("Team offsite", on: .now))
        .frame(width: 300)
}

#Preview("Long notes") {
    var event = SampleEvents.designReview(on: .now, start: 9 * 60)
    event.notes = (1...40).map { "Line \($0) of the agenda, see https://example.com/\($0)" }.joined(separator: "\n")
    return EventDetailsView(event: event)
        .frame(width: 300)
}
#endif
