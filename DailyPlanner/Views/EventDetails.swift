import SwiftUI
#if os(iOS)
import EventKit
import EventKitUI
#endif

/// A calendar event's details, read-only: title, when, calendar, location,
/// link and notes with their links detected, so a meeting link in an
/// invitation is one click away.
///
/// The Mac's event popover, since the Mac has no `EventKitUI`. On iOS the
/// fallback when there's no `EKEvent` to hand to `EKEventViewController`:
/// with `-seedEvents`, in previews, or for an event deleted before the tap.
struct EventDetailsView: View {
    let event: CalendarEvent

    /// Notes taller than this scroll.
    private static let notesMaxHeight: CGFloat = 240

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Self.when(event))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .textSelection(.enabled)

            VStack(alignment: .leading, spacing: 6) {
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
                    Link(destination: url) {
                        Label(url.absoluteString, systemImage: "link")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            .font(.subheadline)

            if let notes = event.notes {
                Divider()
                let text = Text(EventLinks.attributed(notes))
                    .font(.callout)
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
        .padding()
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

#if os(iOS)
/// `EKEventViewController`, read-only, in a navigation controller of its own:
/// it pushes its own screens (the invitee list), which mustn't land on a
/// SwiftUI stack.
struct EventKitEventView: UIViewControllerRepresentable {
    let event: EKEvent
    /// Done, or the event went away.
    let onDone: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = EKEventViewController()
        controller.event = event
        controller.allowsEditing = false
        controller.allowsCalendarPreview = false
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ navigationController: UINavigationController, context: Context) {
        context.coordinator.onDone = onDone
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onDone: onDone)
    }

    final class Coordinator: NSObject, EKEventViewDelegate {
        var onDone: () -> Void

        init(onDone: @escaping () -> Void) {
            self.onDone = onDone
        }

        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) {
            onDone()
        }
    }
}
#endif

// MARK: - Opening

/// Opens `event` read-only on a tap or click, and as a VoiceOver button.
///
/// The popover anchors to the event. On iPhone it adapts to a sheet. On iOS it
/// shows `EKEventViewController` when the store has the `EKEvent`, and
/// `EventDetailsView` otherwise. An event that goes away (deleted, moved,
/// midnight) takes its popover with it, because the view goes away.
private struct EventOpening: ViewModifier {
    let event: CalendarEvent

    /// One presentation of the details. An item rather than a flag plus a
    /// separate state, so the popover reads the `EKEvent` looked up at the
    /// tap: with `isPresented`, its content could still see the old value.
    struct Presentation: Identifiable {
        let id = UUID()
        #if os(iOS)
        /// This occurrence, refreshed; nil shows `EventDetailsView`.
        let ekEvent: EKEvent?
        #endif
    }

    @State private var presentation: Presentation?
    #if os(iOS)
    @Environment(CalendarEventStore.self) private var store: CalendarEventStore?
    #endif

    func body(content: Content) -> some View {
        content
            .contentShape(TimelineStyle.shape)
            .onTapGesture(perform: open)
            .accessibilityAction { open() }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Shows the event's details")
            .popover(item: $presentation, arrowEdge: arrowEdge) { details(for: $0) }
    }

    private var arrowEdge: Edge {
        #if os(macOS)
        .trailing
        #else
        .top
        #endif
    }

    private func open() {
        #if os(iOS)
        presentation = Presentation(ekEvent: store?.ekEvent(for: event))
        #else
        presentation = Presentation()
        #endif
    }

    @ViewBuilder
    private func details(for presentation: Presentation) -> some View {
        #if os(iOS)
        Group {
            if let ekEvent = presentation.ekEvent {
                EventKitEventView(event: ekEvent) { self.presentation = nil }
                    .ignoresSafeArea(edges: .bottom)
            } else {
                NavigationStack {
                    ScrollView { EventDetailsView(event: event) }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(role: .close) { self.presentation = nil }
                            }
                        }
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        // The popover's size on iPad; the wrapped controller has none.
        .frame(idealWidth: 375, idealHeight: presentation.ekEvent == nil ? 420 : 560)
        .presentationCompactAdaptation(.sheet)
        .presentationDetents([.medium, .large])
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
