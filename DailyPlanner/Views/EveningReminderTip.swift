import SwiftUI
import TipKit

/// The one-time offer of the evening reminder on Plan's ended intro
/// ("Tomorrow is planned."), for someone who never set the reminder on this
/// device. Off by default and only in Settings, it's easy to miss otherwise.
///
/// Once per device: TipKit counts each appearance as a showing, so the offer
/// is spent once it has been on screen, whether it was answered or not. The ✕
/// declines it for good; Turn On goes through the reminder's normal
/// permission flow. Who is offered it is `EveningReminderOffer.isDue`.
struct EveningReminderTip: Tip {
    /// Whether the ended intro may offer it now. Transient: re-read from the
    /// reminder's state whenever that changes, never stored.
    @Parameter(.transient) static var isDue: Bool = false

    static let turnOnID = "turnOn"

    /// The evening start in the locale's style, e.g. "18:00".
    let timeLabel: String

    var title: Text {
        Text("Get a reminder each evening?")
    }

    var message: Text? {
        Text("A notification at \(timeLabel) opens the evening session. You can change it in Settings.")
    }

    var image: Image? {
        Image(systemName: "bell")
    }

    var actions: [Action] {
        [Action(id: Self.turnOnID, title: "Turn On")]
    }

    var rules: [Rule] {
        #Rule(Self.$isDue) { $0 == true }
    }

    var options: [any TipOption] {
        // An offer, not a nag.
        Tips.MaxDisplayCount(1)
    }
}

/// The offer under Plan Again, then, after Turn On, one line in its place
/// that says what happened, live from the reminder's state
/// (`EveningReminderOffer.outcome`) and announced to VoiceOver.
///
/// Shown even under VoiceOver, unlike the block-move tip: it offers a
/// setting, not a gesture.
struct EveningReminderOfferRow: View {
    /// Nil in previews without one: then nothing is offered.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The stored start, which the reminder is scheduled from (Plan's own
    /// start changes only when Settings closes).
    @AppStorage(EveningTime.key) private var startMinute = EveningTime.defaultMinute
    @AppStorage(EveningReminderRequest.isOnKey) private var isOn = false
    @AppStorage(EveningReminderWeekdays.key) private var weekdaysRaw = EveningReminderWeekdays.all.rawValue
    /// Turn On was tapped during this visit: the line replaces the tip.
    @State private var accepted = false

    private var weekdays: EveningReminderWeekdays {
        EveningReminderWeekdays(rawValue: weekdaysRaw)
    }

    /// The time the offer and the line name; a corrupt stored value reads as
    /// the default, as it's scheduled.
    private var timeLabel: String {
        TimelineHours.label(forMinute: EveningTime(minuteOfDay: startMinute).minuteOfDay)
    }

    /// Whether the on/off choice was ever stored on this device. `@AppStorage`'s
    /// default can't tell "never chosen" from Off; reread on each render, which
    /// `isOn` changing triggers.
    private var hasChosen: Bool {
        UserDefaults.standard.object(forKey: EveningReminderRequest.isOnKey) != nil
    }

    private var isDue: Bool {
        guard let reminder else { return false }
        return EveningReminderOffer.isDue(
            access: reminder.access, hasChosen: hasChosen, weekdays: weekdays, request: reminder.request
        )
    }

    private var outcome: EveningReminderOffer.Outcome? {
        guard accepted, let reminder else { return nil }
        return EveningReminderOffer.outcome(
            access: reminder.access, isOn: isOn, weekdays: weekdays, request: reminder.request,
            schedule: reminder.schedule, evening: EveningTime(minuteOfDay: startMinute), platform: .current
        )
    }

    var body: some View {
        let outcome = outcome
        VStack(spacing: 0) {
            // Always laid out, so the observers below run: a TipView whose
            // rule isn't met draws nothing, and an empty view never sees
            // `isDue` change, so the rule would never be met.
            Color.clear.frame(height: 0)
            if accepted {
                if let line = outcome?.line {
                    Text(line)
                        .font(TypeScale.footnote)
                        .foregroundStyle(outcome?.isError == true ? AnyShapeStyle(Palette.error) : AnyShapeStyle(.secondary))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
            } else {
                TipView(EveningReminderTip(timeLabel: timeLabel)) { action in
                    if action.id == EveningReminderTip.turnOnID { turnOn() }
                }
                // The bell is decoration; the accent stays on the action,
                // whose white title sits on the deep fill (the Deep Fill Rule).
                .tipImageStyle(.secondary)
                .tint(Palette.accentFill)
                .transition(.opacity)
            }
        }
        .animation(Motion.standard(reduceMotion: reduceMotion), value: accepted)
        .animation(Motion.standard(reduceMotion: reduceMotion), value: outcome?.line)
        .onChange(of: isDue, initial: true) { _, isDue in EveningReminderTip.isDue = isDue }
        // Turn On removes the button VoiceOver was on, and the line may come
        // later (after the system's prompt, or a scheduling pass), so each
        // new line is announced.
        .onChange(of: outcome?.line) { _, line in
            if let line { announceEdit(line) }
        }
    }

    private func turnOn() {
        accepted = true
        reminder?.setOn(true)
        EveningReminderTip(timeLabel: timeLabel).invalidate(reason: .actionPerformed)
    }
}
