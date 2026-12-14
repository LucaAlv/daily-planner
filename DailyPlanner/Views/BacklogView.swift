import os
import SwiftData
import SwiftUI

struct BacklogView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Backlog")

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @Query(Todo.openDescriptor) private var openTodos: [Todo]
    #if os(macOS)
    /// For the context menu's Add to Goal.
    @Query private var goals: [Goal]
    #endif

    /// Set by ⌘N; the quick-entry field takes focus and clears it.
    @Binding var focusQuickEntry: Bool

    /// The draft title, the estimate the next captured todo gets, and whether
    /// the last save failed.
    @State private var entry = QuickEntryState()
    /// The todo just captured; scrolled to once `@Query` has rendered its row.
    @State private var scrollTarget: UUID?
    /// The row tinted after its capture, so the eye finds it at the far end
    /// of the list from the field.
    @State private var highlighted: UUID?
    /// Rows ticked a moment ago, each with the token of its pending
    /// completion; a second tap in that moment takes the tick back.
    @State private var completing: [UUID: UUID] = [:]
    /// Counts taps on a circle, tick or take-back, for the haptic; a row
    /// leaving after its hold plays none.
    @State private var tickFeedback = 0
    /// Shown when a Complete, Delete, reorder, goal or undo fails to save, or
    /// the task detail's Complete or Delete as it closes.
    @State private var failures = SaveFailureAlert()

    var body: some View {
        let backlog = Todo.backlog(from: openTodos, today: clock.today)
        ScrollViewReader { proxy in
            // No EditButton: a long-press (iOS) or click (Mac) drag
            // reorders, and a tap or click still opens the detail.
            // Complete and Delete are swipes (VoiceOver lists them as
            // actions) and, on the Mac, the context menu; iOS has no
            // menu, since a long press is the reorder. Delete also takes a
            // full swipe, as in Mail; Complete stays two steps. No
            // confirmation: both can be undone (shake or ⌘Z, `BacklogUndo`).
            //
            // The List stays when the backlog is empty, with the empty
            // state over it: swapping it out while the keyboard is up
            // (the last row completed or deleted) lost the large title
            // and left quick entry under the keyboard.
            List {
                Section {
                    ForEach(Array(backlog.enumerated()), id: \.element.id) { index, todo in
                        NavigationLink(value: todo) {
                            BacklogRow(todo: todo, isCompleting: completing[todo.id] != nil) { tick(todo) }
                                #if os(iOS)
                                .padding(BacklogStyle.cardPadding)
                                #endif
                        }
                        // The card is the row; a chevron on every one is noise.
                        .navigationLinkIndicatorVisibility(.hidden)
                        .listRowBackground(BacklogRowBackground(isHighlighted: highlighted == todo.id))
                        #if os(iOS)
                        .listRowInsets(EdgeInsets())
                        // The lifted row keeps the card's corners: the
                        // reorder's preview is otherwise the cell's square.
                        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        #endif
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button("Complete", systemImage: "checkmark") { complete(todo) }
                                .tint(Palette.accent)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            // Red stated outright: the app-wide accent tint
                            // otherwise turns the destructive swipe indigo.
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(todo) }
                                .tint(Palette.error)
                        }
                        #if os(macOS)
                        .contextMenu {
                            Button("Complete", systemImage: "checkmark") { complete(todo) }
                            goalMenu(for: todo)
                            Divider()
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(todo) }
                        }
                        #endif
                        .accessibilityActions {
                            if index > 0 {
                                Button("Move Up") { moveTodos(from: [index], to: index - 1, in: backlog) }
                            }
                            if index < backlog.count - 1 {
                                Button("Move Down") { moveTodos(from: [index], to: index + 2, in: backlog) }
                            }
                        }
                    }
                    .onMove { moveTodos(from: $0, to: $1, in: backlog) }
                } header: {
                    if !backlog.isEmpty { BacklogSummary(backlog: backlog) }
                }
            }
            #if os(iOS)
            // Each task its own card: the system's grouped rows, set apart.
            .listRowSpacing(BacklogStyle.cardSpacing)
            .sensoryFeedback(.selection, trigger: tickFeedback)
            // A pull down on the list takes the keyboard with it, as in
            // Messages; quick entry rides down on top of it.
            .scrollDismissesKeyboard(.interactively)
            #endif
            .overlay {
                if backlog.isEmpty { BacklogEmptyState() }
            }
            .quickEntryInset {
                QuickEntryField(
                    text: $entry.title, choice: $entry.choice, saveFailed: entry.saveFailed,
                    focusRequested: $focusQuickEntry, onReturn: submitDraft
                )
            }
            .onChange(of: backlog.last?.id) { _, id in
                guard let id, id == scrollTarget else { return }
                withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) {
                    proxy.scrollTo(id, anchor: .bottom)
                }
                scrollTarget = nil
            }
            .task(id: highlighted) {
                guard highlighted != nil else { return }
                // Cancelled by a newer capture: that row's tint is its own
                // task's to clear.
                do { try await Task.sleep(for: BacklogStyle.landingTintDuration) } catch { return }
                highlighted = nil
            }
        }
        .navigationTitle("Backlog")
        .navigationDestination(for: Todo.self) { todo in
            WhileStored(todo) {
                TodoDetailView(todo: todo, showsBacklogActions: true, onSaveFailed: reportAfterClose)
            }
        }
        .modifier(RecentlyCompletedEntry(today: clock.today, timeZone: clock.timeZone))
        .saveFailureAlert($failures)
    }

    #if os(macOS)
    /// Add to Goal: the open goals, the task's own ticked, and None. iOS has
    /// no row menu (a long press is the reorder); there the task's detail
    /// sets the goal.
    @ViewBuilder
    private func goalMenu(for todo: Todo) -> some View {
        let open = goals.filter(\.isOpen).sorted(by: Goal.isInOrder)
        if !open.isEmpty || todo.goal != nil {
            Menu("Add to Goal") {
                ForEach(open) { goal in
                    Toggle(goal.title, isOn: Binding { todo.goal === goal } set: { isOn in
                        setGoal(isOn ? goal : nil, for: todo)
                    })
                }
                if todo.goal != nil {
                    Divider()
                    Button("None") { setGoal(nil, for: todo) }
                }
            }
        }
    }

    private func setGoal(_ goal: Goal?, for todo: Todo) {
        guard todo.setGoal(goal) else { return }
        save("goal")
    }
    #endif

    /// A tap on a row's circle: the tick shows for a moment, then the row
    /// leaves as a swipe's Complete does. A second tap in that moment takes
    /// it back, so a slip of the thumb costs nothing.
    private func tick(_ todo: Todo) {
        let id = todo.id
        let animation = BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)
        tickFeedback += 1
        if completing[id] != nil {
            withAnimation(animation) { completing[id] = nil }
            return
        }
        let token = UUID()
        withAnimation(animation) { completing[id] = token }
        Task {
            try? await Task.sleep(for: BacklogStyle.tickHold)
            // Still this tick: not taken back, and the row not completed or
            // deleted by a swipe meanwhile (both clear it).
            guard completing[id] == token else { return }
            completing[id] = nil
            // Deleted elsewhere during the hold (another window, a sync).
            guard !todo.isGone else { return }
            complete(todo)
        }
    }

    /// See `Todo.complete`, which saves. A failed save keeps the change
    /// pending, so the row leaves either way; the alert says so, and Undo is
    /// still offered.
    private func complete(_ todo: Todo) {
        completing[todo.id] = nil
        let animation = Motion.standard(reduceMotion: reduceMotion)
        register(failures.attemptUndoable(logger: Self.logger, "Completing a todo") {
            try withAnimation(animation) {
                try todo.completeUndoably(today: clock.today, now: clock.currentDate, in: modelContext)
            }
        })
    }

    /// See `Todo.delete`, which saves and fails as `complete` does.
    private func delete(_ todo: Todo) {
        completing[todo.id] = nil
        let animation = Motion.standard(reduceMotion: reduceMotion)
        register(failures.attemptUndoable(logger: Self.logger, "Deleting a todo") {
            try withAnimation(animation) {
                try todo.deleteUndoably(today: clock.today, now: clock.currentDate, in: modelContext)
            }
        })
    }

    /// The task detail's Complete or Delete failed to save as it closed. On
    /// the next turn, so the alert isn't set while the detail is popping.
    private func reportAfterClose() {
        Task { failures.report() }
    }

    /// See `BacklogUndo.register`. The row comes back where it was, with
    /// `Motion.standard`.
    private func register(_ undo: BacklogUndo?) {
        guard let undo, let undoManager else { return }
        undo.register(
            on: undoManager, in: modelContext, animation: Motion.standard(reduceMotion: reduceMotion),
            failures: $failures, logger: Self.logger
        )
    }

    /// Captures the draft. Returns true to keep the field focused for the next
    /// task, false to end editing.
    private func submitDraft() -> Bool {
        let result = QuickCapture.submit(&entry, in: modelContext, reduceMotion: reduceMotion, logger: Self.logger)
        if let todo = result.captured {
            scrollTarget = todo.id
            highlighted = todo.id
        }
        return result.keepsFocus
    }

    /// `rendered` is the backlog this drop was made on, so a list that changed
    /// since is left alone (see `Todo.moveBacklog`).
    private func moveTodos(from source: IndexSet, to destination: Int, in rendered: [Todo]) {
        do {
            try Todo.moveBacklog(
                fromOffsets: source, toOffset: destination,
                rendered: rendered.map(\.id), today: clock.today, in: modelContext
            )
            save("backlog order")
        } catch {
            Self.logger.error("Reordering the backlog failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// On failure the new order stays in memory and the alert says so.
    private func save(_ what: String) {
        failures.save(modelContext, logger: Self.logger, what)
    }

}

/// What a return in quick entry does, shared by the Backlog and Plan's backlog
/// pane: captures the draft into the backlog, or keeps it on a failed save.
enum QuickCapture {
    /// Returns the captured todo, if any, and whether the field keeps focus.
    static func submit(
        _ entry: inout QuickEntryState, in context: ModelContext, reduceMotion: Bool, logger: Logger
    ) -> (captured: Todo?, keepsFocus: Bool) {
        let outcome: QuickEntryState.Outcome
        let animation = BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)
        var captured: Todo?
        do {
            // Animated, so the new row lands in place instead of popping in.
            captured = try withAnimation(animation) {
                try Todo.capture(title: entry.title, estimateMinutes: entry.choice.minutes, in: context)
            }
            outcome = captured == nil ? .blank : .captured
        } catch {
            // `finish` keeps the draft and the estimate so nothing typed is lost.
            logger.error("Saving captured todo failed: \(error.localizedDescription, privacy: .public)")
            announceSaveFailure()
            outcome = .failed
        }
        // Doesn't touch focus: only picker actions do (see `QuickEntryField`).
        let keepsFocus = withAnimation(animation) { entry.finish(outcome) }
        return (captured, keepsFocus)
    }

    /// Posted here rather than from an `onChange` of `saveFailed`: a second
    /// failure in a row doesn't change the flag, so nothing would fire. High
    /// priority, so the focus changes around a return don't cut it off.
    private static func announceSaveFailure() {
        var message = AttributedString(QuickEntryState.saveFailedMessage)
        message.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(message).post()
    }
}

/// A backlog todo: a circle to tick it off where the list allows that, its
/// title over its goal's name, and its estimate on the trailing edge.
struct BacklogRow: View {
    let todo: Todo
    /// Ticked a moment ago and about to leave the list.
    var isCompleting = false
    /// False under a heading that already names the goal (planning's goal
    /// sections).
    var showsGoal = true
    /// Ticks the todo off. Nil leaves the circle out: Plan's rows are for
    /// dragging onto the day.
    var onComplete: (() -> Void)?

    @ScaledMetric private var trailingMinWidth = BacklogStyle.trailingMinWidth
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // At accessibility sizes the estimate goes under the title: beside it,
        // it left the title a word or two ("Call the b…").
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BacklogStyle.stackedSpacing))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: BacklogStyle.rowSpacing))
        HStack(spacing: BacklogStyle.checkboxSpacing) {
            if let onComplete { checkbox(onComplete) }
            layout {
                VStack(alignment: .leading, spacing: BacklogStyle.goalSpacing) {
                    Text(todo.title)
                        .font(BacklogStyle.titleFont)
                        .foregroundStyle(isCompleting ? .secondary : .primary)
                        .lineLimit(stacked ? BacklogStyle.stackedTitleLines : 2)
                    if showsGoal, let goal = todo.goal {
                        Text(goal.title)
                            .font(BacklogStyle.goalFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let minutes = todo.estimateMinutes {
                    Text(Estimate.short(minutes: minutes))
                        .font(BacklogStyle.estimateFont)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .frame(minWidth: stacked ? nil : trailingMinWidth, alignment: stacked ? .leading : .trailing)
                }
            }
        }
        // While ticked, a tap anywhere on the row takes the tick back. Left to
        // the circle alone, a second tap reached the row's link instead and
        // opened the task, which then completed under its own detail.
        .overlay {
            if isCompleting, let onComplete {
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: onComplete)
            }
        }
        // One element: VoiceOver completes through the row's Complete action.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    /// The circle, as on Today and in Review: accent while there's something
    /// to do, a filled grey check once ticked. A 44 pt target taken back out
    /// of the layout, so the row doesn't grow.
    private func checkbox(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: isCompleting ? "checkmark.circle.fill" : "circle")
                .font(BacklogStyle.checkboxFont)
                .foregroundStyle(isCompleting ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.accent))
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                .frame(width: BacklogStyle.checkboxHit, height: BacklogStyle.checkboxHit)
                .contentShape(Rectangle())
        }
        // Borderless, so the tap is the circle's and not the row's link.
        .buttonStyle(.borderless)
        .padding(-BacklogStyle.checkboxOutset)
    }

    private var accessibilityLabel: String {
        let estimate = todo.estimateMinutes.map { Estimate.spoken(minutes: $0) } ?? "no estimate"
        let goal = showsGoal ? todo.goal.map { ", goal \($0.title)" } ?? "" : ""
        return "\(todo.title), \(estimate)\(goal)"
    }
}

/// The line under the Backlog's title: how many tasks wait, and the time
/// those with an estimate add up to.
private struct BacklogSummary: View {
    let backlog: [Todo]

    var body: some View {
        let minutes = backlog.compactMap(\.estimateMinutes).reduce(0, +)
        let tasks = "\(backlog.count) \(backlog.count == 1 ? "task" : "tasks")"
        Text(minutes > 0 ? "\(tasks) · \(Estimate.short(minutes: minutes)) estimated" : tasks)
            .font(BacklogStyle.summaryFont)
            // The colour itself: `.secondary` inside a header is a step of
            // the header's own grey, and too faint to read.
            .foregroundStyle(Color.secondary)
            .textCase(nil)
            // Under the title, not indented with the cards' text.
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: Spacing.s, trailing: 0))
            .accessibilityLabel(minutes > 0 ? "\(tasks), \(Estimate.spoken(minutes: minutes)) estimated" : tasks)
    }
}

/// A row's card: the system's grouped cell, washed with the accent for a
/// moment after its capture.
private struct BacklogRowBackground: View {
    var isHighlighted: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The wash stays in the tree and fades here: the list swaps a row's
        // background without animating it, whatever the transaction says.
        let wash = Palette.accentWash(in: colorScheme).opacity(isHighlighted ? 1 : 0)
        Group {
            #if os(iOS)
            // Rounded itself, not only by the list's clip: a swipe slides the
            // row out from under that clip, and a plain fill then ended in a
            // straight edge beside the action instead of staying a card.
            Color(uiColor: .secondarySystemGroupedBackground).overlay(wash)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            #else
            RoundedRectangle(cornerRadius: Radius.block, style: .continuous).fill(wash)
            #endif
        }
        .animation(reduceMotion ? nil : BacklogStyle.landingFade, value: isHighlighted)
    }
}

extension View {
    /// Pins quick entry below a backlog list. On iOS it is a bar, so the list
    /// blurs out softly behind the glass field instead of running under it.
    func quickEntryInset(@ViewBuilder _ content: () -> some View) -> some View {
        #if os(iOS)
        safeAreaBar(edge: .bottom, spacing: 0, content: content)
        #else
        safeAreaInset(edge: .bottom, spacing: 0, content: content)
        #endif
    }
}

/// Always-visible quick entry, pinned below the backlog (and Plan's backlog
/// pane): the estimate chips above the field. On iOS the two share one glass
/// card that floats over the list, like Messages' field; the Mac, which has
/// no glass on macOS 15, keeps its bordered field on the bar.
struct QuickEntryField: View {
    @Binding var text: String
    @Binding var choice: EstimateChoice
    /// Shows the save-failure message below the field.
    var saveFailed: Bool
    /// Set from outside (⌘N) to focus the field; cleared once handled.
    @Binding var focusRequested: Bool
    /// Called on return; true keeps the field focused, false ends editing.
    var onReturn: () -> Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: BacklogStyle.entrySpacing) {
            EstimatePicker(choice: choice, onChange: handlePicker)
            field
            if saveFailed {
                Label(QuickEntryState.saveFailedMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(BacklogStyle.saveErrorFont)
                    .foregroundStyle(Palette.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        #if os(iOS)
        .padding(.horizontal, BacklogStyle.entryCardPadding)
        .padding(.vertical, BacklogStyle.entryCardVerticalPadding)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
        #else
        .padding(Spacing.l)
        .background(.bar)
        #endif
        // `initial`, so a request made before the Backlog was first shown
        // still lands once the field exists.
        .onChange(of: focusRequested, initial: true) { _, requested in
            guard requested else { return }
            focusRequested = false
            requestFocus()
        }
    }

    /// Every picker action lands here, and it's the only place that focuses
    /// the field: picking an estimate means a title comes next. Capture and
    /// blank return change `choice` too but must leave focus alone, so
    /// nothing watches `choice` for this.
    private func handlePicker(_ new: EstimateChoice) {
        withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) { choice = new }
        requestFocus()
    }

    /// A hardware Tab, ⇧Tab, ↑ or ↓ in the field. The caret stays put, so the
    /// flow is type, Tab, return. Returns false when the key isn't an estimate
    /// key right now (↑/↓ without Custom), so the field handles it as usual.
    /// Leaves focus alone and plays no haptic, unlike a chip tap.
    private func handleKey(_ key: EstimateKey) -> Bool {
        guard let new = choice.pressing(key) else { return false }
        guard new != choice else { return true }
        withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) { choice = new }
        // Clicks don't need this: the chip's selected trait already reads.
        AccessibilityNotification.Announcement(new.spoken).post()
        return true
    }

    #if os(iOS)
    @State private var focusRequest = 0
    /// Each new value submits the field as a return does.
    @State private var submitRequest = 0

    private var field: some View {
        let canSend = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: Spacing.s) {
            Image(systemName: "plus")
                .font(BacklogStyle.entryGlyphFont)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            KeyboardKeepingTextField(
                placeholder: "New task", text: $text, focusRequest: focusRequest, submitRequest: submitRequest,
                canHandle: { choice.pressing($0) != nil }, onKey: { _ = handleKey($0) }, onReturn: onReturn
            )
            if canSend {
                // What return does, for a thumb that's nearer the field; it
                // goes through the field, so the text is synced the same way.
                Button { submitRequest += 1 } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(BacklogStyle.sendFont)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Palette.onAccent, Palette.accentFill)
                        .frame(width: BacklogStyle.chipHitHeight, height: BacklogStyle.chipHitHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-BacklogStyle.sendOutset)
                .accessibilityLabel("Add Task")
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .frame(minHeight: BacklogStyle.entryFieldHeight)
        .animation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion), value: canSend)
        // The whole line is the field, not just its text.
        .contentShape(Rectangle())
        .onTapGesture(perform: requestFocus)
    }

    private func requestFocus() {
        focusRequest += 1
    }
    #else
    @FocusState private var isFocused: Bool
    /// The AppKit field behind the `TextField`, captured when it gains focus,
    /// so the key monitor acts only on keys its own field editor receives.
    @State private var entryField = WeakTextField()
    /// The local key-down monitor, installed while the field is focused.
    @State private var keyMonitor: Any?

    // No `selection:` binding: SwiftUI keeps the caret's `String.Index` and
    // applies it to the cleared draft after a capture, which traps.
    private var field: some View {
        TextField("New task", text: $text)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit { isFocused = onReturn() }
            .textFieldStyle(.roundedBorder)
            .onChange(of: isFocused) { _, focused in
                if focused {
                    captureEntryField()
                    installKeyMonitor()
                } else {
                    removeKeyMonitor()
                }
            }
            // A tab switch or a pushed detail keeps `isFocused`, so nothing
            // above fires when quick entry comes back.
            .onAppear { if isFocused { installKeyMonitor() } }
            .onDisappear(perform: removeKeyMonitor)
    }

    /// A turn later, once the field's editor is the window's first responder.
    private func captureEntryField() {
        let entryField = entryField
        DispatchQueue.main.async {
            let editor = NSApp.keyWindow?.firstResponder as? NSTextView
            entryField.field = editor?.isFieldEditor == true ? editor?.delegate as? NSTextField : nil
        }
    }

    /// A local monitor rather than `.onKeyPress`: the system takes ⇧Tab
    /// before SwiftUI sees it. Returning nil swallows the key.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        let entryField = entryField
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let key = Self.estimateKey(for: event),
                  let field = entryField.field, let window = field.window, event.window === window,
                  // Quick entry's own editor, not another field in the window.
                  let editor = window.firstResponder as? NSTextView, editor.isFieldEditor,
                  editor.delegate === field,
                  // An input method composing text keeps Tab and the arrows.
                  !editor.hasMarkedText(),
                  handleKey(key)
            else { return event }
            return nil
        }
    }

    private func removeKeyMonitor() {
        guard let keyMonitor else { return }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
    }

    /// Tab, ⇧Tab, ↑ and ↓ with nothing else held, so ⌃Tab still moves focus on.
    private static func estimateKey(for event: NSEvent) -> EstimateKey? {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard modifiers.isDisjoint(with: [.control, .option, .command]) else { return nil }
        switch event.keyCode {
        case 48: return modifiers.contains(.shift) ? .backTab : .tab
        case 126 where !modifiers.contains(.shift): return .up
        case 125 where !modifiers.contains(.shift): return .down
        default: return nil
        }
    }

    /// A click on a chip leaves focus in the field, so this only acts when the
    /// field wasn't focused (Full Keyboard Access, or clicked elsewhere first).
    private func requestFocus() {
        guard !isFocused else { return }
        isFocused = true
        // Gaining focus selects the whole draft, so put the caret at its end a
        // turn later; otherwise the next keystroke would replace the draft. By
        // then the field's editor is the window's first responder.
        DispatchQueue.main.async {
            (NSApp.keyWindow?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil)
        }
    }
    #endif
}

#if os(macOS)
/// Holds quick entry's `NSTextField` without keeping it alive.
private final class WeakTextField {
    weak var field: NSTextField?
}
#endif

#if os(iOS)
/// A `UITextField`, because returning false from `textFieldShouldReturn` keeps
/// the keyboard up. SwiftUI's field ends editing on return, and re-focusing it
/// makes the keyboard drop and come back on every task.
private struct KeyboardKeepingTextField: UIViewRepresentable {
    var placeholder: String
    @Binding var text: String
    /// Each new value focuses the field and raises the keyboard.
    var focusRequest: Int
    /// Each new value submits the field as a return does (the send button).
    var submitRequest: Int
    /// Whether a hardware key changes the estimate right now. Reads the live
    /// choice, which can be ahead of the last `updateUIView`.
    var canHandle: (EstimateKey) -> Bool
    /// A hardware Tab, ⇧Tab, ↑ or ↓ that changes the estimate.
    var onKey: (EstimateKey) -> Void
    /// Called on return; false ends editing and dismisses the keyboard.
    var onReturn: () -> Bool

    func makeUIView(context: Context) -> EstimateKeyTextField {
        let field = EstimateKeyTextField()
        field.borderStyle = .none
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.returnKeyType = .done
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: EstimateKeyTextField, context: Context) {
        context.coordinator.parent = self
        field.canHandle = canHandle
        field.onKey = onKey
        field.placeholder = placeholder
        if field.text != text { field.text = text }
        if focusRequest != context.coordinator.lastFocusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            // Deferred: becoming first responder during a SwiftUI update is unreliable.
            DispatchQueue.main.async { field.becomeFirstResponder() }
        }
        if submitRequest != context.coordinator.lastSubmitRequest {
            context.coordinator.lastSubmitRequest = submitRequest
            // Deferred: a submit writes the binding, which a SwiftUI update can't.
            let coordinator = context.coordinator
            DispatchQueue.main.async { coordinator.submit(field) }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: EstimateKeyTextField, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        return CGSize(width: width, height: field.intrinsicContentSize.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: KeyboardKeepingTextField
        /// Starts at the initial request, so the field doesn't take focus on appear.
        var lastFocusRequest: Int
        var lastSubmitRequest: Int

        init(parent: KeyboardKeepingTextField) {
            self.parent = parent
            lastFocusRequest = parent.focusRequest
            lastSubmitRequest = parent.submitRequest
        }

        @objc func textChanged(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            submit(field)
            return false
        }

        /// A return, or a tap on the send button.
        func submit(_ field: UITextField) {
            // The send button can be tapped while an input method composes;
            // a return has committed that already.
            field.unmarkText()
            // Return can commit an autocorrection without an editing-changed
            // event, so capture what the field shows, not the last synced text.
            parent.text = field.text ?? ""
            if !parent.onReturn() { field.resignFirstResponder() }
            // Cleared after a capture, unchanged if the save failed. Set here
            // rather than waiting for `updateUIView`, so the next keystroke
            // can't land in the old text.
            field.text = parent.text
        }
    }
}

/// Takes hardware Tab, ⇧Tab, ↑ and ↓ ahead of text input and focus movement
/// when they change the estimate. Key commands fire only for hardware keys,
/// so the on-screen keyboard is unaffected.
private final class EstimateKeyTextField: UITextField {
    var canHandle: (EstimateKey) -> Bool = { _ in false }
    var onKey: (EstimateKey) -> Void = { _ in }

    private static let commands = [
        command("\t", [], #selector(tab)),
        command("\t", .shift, #selector(backTab)),
        command(UIKeyCommand.inputUpArrow, [], #selector(up)),
        command(UIKeyCommand.inputDownArrow, [], #selector(down)),
    ]

    private static func command(
        _ input: String, _ modifiers: UIKeyModifierFlags, _ action: Selector
    ) -> UIKeyCommand {
        let command = UIKeyCommand(input: input, modifierFlags: modifiers, action: action)
        command.wantsPriorityOverSystemBehavior = true
        return command
    }

    override var keyCommands: [UIKeyCommand]? {
        (super.keyCommands ?? []) + Self.commands
    }

    @objc private func tab() { onKey(.tab) }
    @objc private func backTab() { onKey(.backTab) }
    @objc private func up() { onKey(.up) }
    @objc private func down() { onKey(.down) }

    /// False when the key isn't ours right now, so UIKit's own behaviour runs:
    /// while an input method composes text, or ↑/↓ without Custom.
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let key: EstimateKey? = switch action {
        case #selector(tab): .tab
        case #selector(backTab): .backTab
        case #selector(up): .up
        case #selector(down): .down
        default: nil
        }
        guard let key else { return super.canPerformAction(action, withSender: sender) }
        return markedTextRange == nil && canHandle(key)
    }
}
#endif

// MARK: - Previews

private struct BacklogPreview: View {
    let container: ModelContainer

    init(_ todos: [(title: String, estimate: Int?)]) {
        container = try! AppSchema.inMemoryContainer()
        for (index, todo) in todos.enumerated() {
            container.mainContext.insert(
                Todo(title: todo.title, estimateMinutes: todo.estimate, backlogSortIndex: Double(index))
            )
        }
    }

    var body: some View {
        NavigationStack { BacklogView(focusQuickEntry: .constant(false)) }
            .environment(DayClock())
            .modelContainer(container)
    }
}

#Preview("Empty") {
    BacklogPreview([])
}

#Preview("Tasks") {
    BacklogPreview([
        ("Call the bank", 30), ("Renew passport", nil), ("Fix the bike light", 90),
        ("Read chapter 4", nil), ("Sort out the insurance paperwork for the flat before the deadline", 750),
    ])
}
