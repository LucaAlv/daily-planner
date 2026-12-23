import Foundation
import Testing

/// Two Mac windows share one `PlanDragSession`; each keeps a `WindowDrag`
/// for the drag it began itself. Fresh sessions here, never `shared`.
@Suite("Plan drag session")
struct PlanDragSessionTests {
    let session = PlanDragSession()
    let day = CalendarDay(year: 2026, month: 3, day: 28)

    @discardableResult
    func beginTask(_ title: String = "Task") -> UUID {
        let drag = PlanDragSession.Drag(title: title, minutes: 30, kind: .task, day: nil, todoID: UUID())
        session.begin(drag)
        return drag.id
    }

    // Value: protects=a drag begun in one Mac window is there for a second window to take, for a backlog row and an Anytime row (#129); fails_when=what's dragged is kept per window; why_new=the second window used to refuse every drag; seam=PlanDragSession; no_claim=SwiftUI redrawing the second window mid-drag (checked by hand)
    @Test func aDragBegunInOneWindowIsTakenByASecond() {
        var source = WindowDrag(session: session)
        let target = WindowDrag(session: session)

        source.begin(PlanDragSession.Drag(title: "Renew passport", minutes: nil, kind: .task, day: nil, todoID: UUID()))
        #expect(session.current?.title == "Renew passport")
        #expect(target.id == nil)
        #expect(PlanDrop.takes(session.current, on: .grid, day: day, today: day, taskIsOpenHere: false))
        #expect(PlanDrop.takes(session.current, on: .strip, day: day, today: day, taskIsOpenHere: false))

        source.begin(PlanDragSession.Drag(title: "Water the plants", minutes: 15, kind: .anytimeBlock, day: day, todoID: UUID()))
        #expect(PlanDrop.takes(session.current, on: .grid, day: day.next, today: day, taskIsOpenHere: false))
        #expect(PlanDrop.takes(session.current, on: .strip, day: day.next, today: day, taskIsOpenHere: false))
    }

    // Value: protects=a drag ends by its own end only, so one window's late end never clears a drag another window has begun; fails_when=end clears whatever is current; why_new=shared state makes every clear reach the other window; seam=PlanDragSession; no_claim=when the system reports an end
    @Test func onlyItsOwnEndClearsADrag() {
        let old = beginTask("Old")
        let new = beginTask("New")
        #expect(session.current?.title == "New")

        session.end(old)
        session.end(nil)
        session.end(UUID())
        #expect(session.current?.id == new)

        session.end(new)
        #expect(session.current == nil)
    }

    // Value: protects=a click clears a drag the system never reported as cancelled (macOS 15 to 25), a window's that began none too; fails_when=a leftover needs its own id to go; why_new=no window may own the leftover any more; seam=WindowDrag; no_claim=which clicks call it
    @Test(arguments: [true, false])
    func aClickClearsALeftover(onePointer: Bool) {
        var window = WindowDrag(session: session)
        beginTask()
        window.clicked(onePointer: onePointer)
        #expect(session.current == nil)
    }

    // MARK: WindowDrag

    func begin(_ window: inout WindowDrag, _ title: String = "Task") {
        window.begin(PlanDragSession.Drag(title: title, minutes: 30, kind: .task, day: nil, todoID: UUID()))
    }

    // Value: protects=a drop ends its drag for every window, and only the window that began it tidies up its bubble or drawer; fails_when=the target tidies for a drag it never had, or the source is never told; why_new=a drop now happens in a window that didn't begin the drag; seam=WindowDrag; no_claim=what tidying does
    @Test func aDropInAnotherWindowEndsTheDragAndTheSourceTidiesOnce() {
        var source = WindowDrag(session: session), target = WindowDrag(session: session)
        begin(&source)
        let lost = source.lost()
        #expect(!lost)
        let dropped = session.current?.id

        let tidied = target.handled(dropped)
        #expect(!tidied)
        #expect(session.current == nil)
        let lost2 = source.lost()
        #expect(lost2)
        let lost3 = source.lost()
        #expect(!lost3)
        #expect(source.id == nil)
    }

    // Value: protects=a drop in the window that began the drag tidies up there, as before; fails_when=only a lost drag tidies; why_new=the clear moved out of the views; seam=WindowDrag; no_claim=what tidying does
    @Test func aDropInItsOwnWindowTidiesUpAtOnce() {
        var window = WindowDrag(session: session)
        begin(&window)
        let own1 = window.id
        let tidied = window.handled(own1)
        #expect(tidied)
        #expect(session.current == nil)
        let lost = window.lost()
        #expect(!lost)
    }

    // Value: protects=choosing Add to … after a cancelled drag clears the leftover, and that add being handled later doesn't end a drag begun meanwhile; fails_when=the leftover is orphaned, or a nil id ends the current drag; why_new=an add shares the handler with drops; seam=WindowDrag; no_claim=when the prompt opens
    @Test func anAddEndsItsWindowsLeftoverAndNothingLater() {
        var window = WindowDrag(session: session), other = WindowDrag(session: session)
        begin(&window)
        window.letGo()
        #expect(session.current == nil)
        #expect(window.id == nil)

        begin(&other)
        let tidied = window.handled(nil)
        #expect(!tidied)
        #expect(session.current?.id == other.id)
    }

    // Value: protects=a page turn or a closed window in one window leaves another window's drag running; fails_when=letting go clears whatever is current; why_new=every clear used to be per window; seam=WindowDrag; no_claim=which events let go
    @Test func lettingGoLeavesAnotherWindowsDragAlone() {
        var window = WindowDrag(session: session), other = WindowDrag(session: session)
        begin(&window)
        begin(&other)
        window.letGo()
        #expect(session.current?.id == other.id)
        let lost = other.lost()
        #expect(!lost)
    }

    // Value: protects=a drag's end reported late, or a prompt that waited for its drop, leaves a newer drag alone, in the same window or another; fails_when=either clears by window, or by "a drag is set"; why_new=both run 400 ms later; seam=WindowDrag; no_claim=the 400 ms
    @Test func aLateEndLeavesANewerDragAlone() {
        var window = WindowDrag(session: session)
        begin(&window, "Old")
        let old = window.id
        begin(&window, "New")
        let tidied = window.ended(old)
        #expect(!tidied)
        let tidied2 = window.handled(old)
        #expect(!tidied2)
        #expect(session.current?.title == "New")
        #expect(window.id == session.current?.id)

        let own3 = window.id
        let tidied3 = window.ended(own3)
        #expect(tidied3)
        #expect(session.current == nil)
        #expect(window.id == nil)
    }

    // Value: protects=an end reported with no drag of this window's left tidies nothing, so a drawer you pulled down stays; fails_when=nil equals nil counts as its own; why_new=the drop may have ended it first; seam=WindowDrag; no_claim=the drawer
    @Test func anEndWithNothingCapturedTidiesNothing() {
        var window = WindowDrag(session: session)
        let tidied = window.ended(nil)
        #expect(!tidied)
        let tidied2 = window.handled(nil)
        #expect(!tidied2)
        let lost = window.lost()
        #expect(!lost)
    }

    // Value: protects=a drag begun in a second window takes over from a leftover, and the first window's hidden bubble comes back once; fails_when=the superseded window isn't told, or is told twice; why_new=before macOS 26 a cancelled drag leaves one behind; seam=WindowDrag; no_claim=the bubble
    @Test func aSupersededWindowTidiesOnce() {
        var first = WindowDrag(session: session), second = WindowDrag(session: session)
        begin(&first)
        begin(&second)
        let lost = first.lost()
        #expect(lost)
        let lost2 = first.lost()
        #expect(!lost2)
        let lost3 = second.lost()
        #expect(!lost3)
        #expect(session.current?.id == second.id)
    }

    // Value: protects=a strip row's end is the window's to tidy at once, while the shared drag stays until its id is ended, so the other window's strip doesn't collapse as the row lands; fails_when=releasing also ends it; why_new=the row's drop is handled a moment after its end; seam=WindowDrag; no_claim=the 400 ms
    @Test func aReleasedRowStaysCurrentUntilItsIDIsEnded() {
        var window = WindowDrag(session: session)
        begin(&window)
        let id = window.id
        let released = window.release()
        #expect(released == id)
        #expect(session.current?.id == id)
        let lost = window.lost()
        #expect(!lost)
        let released2 = window.release()
        #expect(released2 == nil)
        session.end(id)
        #expect(session.current == nil)
    }

    // Value: protects=a click in any window clears a leftover begun in another; fails_when=a click only lets go of its own window's; why_new=the leftover lights every window; seam=WindowDrag; no_claim=which clicks call it
    @Test func aClickClearsAnotherWindowsLeftover() {
        var window = WindowDrag(session: session), other = WindowDrag(session: session)
        begin(&other)
        window.clicked(onePointer: true)
        #expect(session.current == nil)
        let lost = other.lost()
        #expect(lost)
    }

    // Value: protects=on the iPad a tap with a second finger leaves a row held by the first draggable, as before windows shared the drag, while a backlog drag left over still goes; fails_when=any tap clears any drag; why_new=the tap's clear used to reach backlog drags only (#129); seam=WindowDrag; no_claim=which taps call it
    @Test func aSecondFingersTapLeavesAHeldRowAlone() {
        var window = WindowDrag(session: session)
        window.begin(PlanDragSession.Drag(title: "Row", minutes: 15, kind: .anytimeBlock, day: day, todoID: UUID()))
        let held = window.id
        window.clicked(onePointer: false)
        #expect(session.current?.id == held)
        #expect(window.id == held)

        begin(&window)
        window.clicked(onePointer: false)
        #expect(session.current == nil)
        #expect(window.id == nil)
    }
}
