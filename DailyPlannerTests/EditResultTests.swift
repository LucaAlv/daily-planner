import Testing

@Suite("Edit result")
struct EditResultTests {
    @Test func savedAndUnsavedCountAsChanged() {
        #expect(EditResult.saved.changed)
        #expect(EditResult.unsaved.changed)
        #expect(!EditResult.unchanged.changed)
    }

    @Test func announcementSaysWhenItIsntSavedYet() {
        #expect(EditResult.saved.announcement("Run removed") == "Run removed")
        #expect(EditResult.unsaved.announcement("Run removed") == "Run removed, not saved yet")
        #expect(EditResult.unchanged.announcement("Run removed") == nil)
    }
}
