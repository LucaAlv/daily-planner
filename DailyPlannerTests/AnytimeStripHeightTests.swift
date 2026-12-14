import CoreGraphics
import Testing

@Suite("Anytime strip height")
struct AnytimeStripHeightTests {
    /// iPhone's: 44 pt rows 2 pt apart, two rows before it scrolls at two and a half.
    let height = AnytimeStripHeight(rowHeight: 44, gap: 2, visibleRows: 2, cappedRows: 2.5)

    // Value: protects=the collapsed strip is as tall as its rows up to the cap, then shows a part row; fails_when=the cap or the gap arithmetic changes; why_new=the height moved out of the view into a testable type; seam=none; no_claim=the scroll edge fade
    @Test func collapsedGrowsToTheCapThenShowsAPartRow() {
        #expect(height.collapsed(rows: 0) == 0)
        #expect(height.collapsed(rows: 1) == 44)
        #expect(height.collapsed(rows: 2) == 90)
        #expect(height.collapsed(rows: 3) == 2.5 * 46)
        #expect(height.collapsed(rows: 9) == 2.5 * 46)
    }

    // Value: protects=the expand arrow shows only while rows are hidden; fails_when=it shows for a strip that already shows every row; why_new=new control; seam=none; no_claim=the arrow's drawing
    @Test func expandsOnlyWhileRowsAreHidden() {
        #expect(!height.isExpandable(rows: 0))
        #expect(!height.isExpandable(rows: 2))
        #expect(height.isExpandable(rows: 3))
    }

    // Value: protects=expanded, the strip shows every row while they fit in its limit (3/5 of the page), then scrolls with a part row showing there's more; fails_when=it grows past the limit or cuts at a full row; why_new=new behaviour; seam=none; no_claim=what the limit is measured from
    @Test func expandedShowsEveryRowUpToItsLimit() {
        #expect(height.expanded(rows: 5, maxHeight: 400) == CGFloat(5 * 44 + 4 * 2))
        // 400 pt holds 8.5 rows of 46: the ninth row and on scroll.
        #expect(height.expanded(rows: 12, maxHeight: 400) == 8.5 * 46)
        #expect(height.expanded(rows: 12, maxHeight: 400) <= 400)
    }

    // Value: protects=expanding never shrinks the strip, even on a page too short for the limit to hold the collapsed rows; fails_when=a small limit wins over the collapsed height; why_new=new behaviour; seam=none; no_claim=landscape layout
    @Test func expandedIsNeverShorterThanCollapsed() {
        #expect(height.expanded(rows: 12, maxHeight: 50) == height.collapsed(rows: 12))
        #expect(height.expanded(rows: 1, maxHeight: 400) == 44)
    }

    // Value: protects=the arrow is offered only where the collapsed rows leave room for it under the Anytime label; fails_when=compact accessibility sizes (1.5 rows) get an arrow that makes the strip half a row taller with blank space; why_new=review finding (three readers); seam=AnytimeStripHeight; no_claim=the gutter's drawing
    @Test func noArrowWhereTheCollapsedRowsCantHoldItUnderTheLabel() {
        let short = AnytimeStripHeight(rowHeight: 60, gap: 2, visibleRows: 1, cappedRows: 1.5)
        #expect(!short.isExpandable(rows: 5))
        // Still capped, scrolling as before.
        #expect(short.collapsed(rows: 5) == 1.5 * 62)
    }
}
