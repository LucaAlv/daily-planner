import Foundation
import Testing

/// Opening the evening session closes Recently Completed, and on the Mac its
/// pushed task detail then gets no `onDisappear`. So the sheet writes the
/// drafts of every task detail in it before it closes (#220), rather than
/// leaving each to notice the session opening in time.
@Suite("Session open drafts")
struct SessionOpenDraftsTests {
    let task = UUID()
    let other = UUID()

    @Test func closingWritesEveryOpenDetailOnce() {
        let drafts = SheetDrafts()
        var written: [UUID] = []
        drafts.add(task) { written.append(task) }
        drafts.add(other) { written.append(other) }
        drafts.commitAll()
        #expect(written.sorted { $0.uuidString < $1.uuidString } == [task, other].sorted { $0.uuidString < $1.uuidString })
    }

    @Test func aClosedDetailIsNotWrittenAgain() {
        let drafts = SheetDrafts()
        var written = 0
        drafts.add(task) { written += 1 }
        drafts.remove(task)
        drafts.commitAll()
        #expect(written == 0)
    }

    /// iOS shows a detail again when the one above it pops: it's still one.
    @Test func aDetailShownAgainIsWrittenOnce() {
        let drafts = SheetDrafts()
        var written = 0
        drafts.add(task) { written += 1 }
        drafts.add(task) { written += 1 }
        drafts.commitAll()
        #expect(written == 1)
    }
}
