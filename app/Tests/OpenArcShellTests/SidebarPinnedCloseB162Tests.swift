import XCTest
import AppKit
import OpenArcModel
import OpenArcEngine
@testable import OpenArcShell

/// B162 (user, 2026-11-04): a pinned row's — closes the page and keeps the pin ([06 §16.1]
/// observed); once the page is closed the row shows ✕, which archives the tab. The sidebar list
/// keeps its scroll offset when the sidebar is shown again.
@MainActor
final class SidebarPinnedCloseB162Tests: XCTestCase {
    func testAccessoryActionFollowsTheLoadedState_06_16_1() {
        XCTAssertEqual(SidebarTabRowView.accessoryAction(area: .pinned, isLoaded: true), .unloadKeepingPin)
        XCTAssertEqual(SidebarTabRowView.accessoryAction(area: .pinned, isLoaded: false), .archive)
        XCTAssertEqual(SidebarTabRowView.accessoryAction(area: .today, isLoaded: true), .archive)
        XCTAssertEqual(SidebarTabRowView.accessoryAction(area: .today, isLoaded: false), .archive)
    }

    func testMinusThenCrossArchivesThePinnedTab_06_16_1() async {
        let f = SidebarFixture()
        let (vm, _) = makeSidebarViewModel(f)
        vm.selectTab(f.pinnedTab)
        await vm.settleEngineWork()
        let tab = vm.workspace.tabs[f.pinnedTab]!
        XCTAssertTrue(vm.tabRowState(tab, depth: 0, area: .pinned, palette: vm.palette).isLoaded)

        vm.unloadPinnedTab(f.pinnedTab)
        await vm.settleEngineWork()
        let unloaded = vm.tabRowState(vm.workspace.tabs[f.pinnedTab]!, depth: 0, area: .pinned, palette: vm.palette)
        XCTAssertFalse(unloaded.isLoaded, "the row now shows ✕")
        XCTAssertEqual(SidebarTabRowView.accessoryAction(area: .pinned, isLoaded: unloaded.isLoaded), .archive)

        vm.closeTab(f.pinnedTab)
        XCTAssertEqual(vm.workspace.tabs[f.pinnedTab]?.meta.isTombstone, true)
        XCTAssertNotNil(vm.workspace.archive[f.pinnedTab])
        vm.stop()
    }

    /// A rebuilt list scrolls back to the recorded offset once its content is tall enough, and
    /// does not record its own first offset (the top) over it.
    func testRebuiltListReturnsToTheRecordedOffset() throws {
        let scrollView = NSScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 300))
        let document = FlippedView(frame: CGRect(x: 0, y: 0, width: 200, height: 2000))
        scrollView.documentView = document
        var recorded: [CGFloat] = []
        let hook = SidebarNSScrollHook()
        hook.pendingRestoreOffset = 640
        hook.onOffset = { recorded.append($0) }
        hook.scrollView = scrollView
        XCTAssertEqual(try XCTUnwrap(hook.metrics).offset, 640, accuracy: 0.5)
        XCTAssertNil(hook.pendingRestoreOffset)
        XCTAssertFalse(recorded.contains(0), "the top was never recorded over the saved offset")
        XCTAssertEqual(try XCTUnwrap(recorded.last), 640, accuracy: 0.5)
    }

    /// B254: rows closed while the list was away leave the content too short for the saved
    /// offset. The restore runs once the document has its laid-out height, clamped, instead of
    /// waiting for a height that never comes (the list stayed at the top).
    func testRestoreRunsWhenTheContentShrankWhileAway() throws {
        let scrollView = NSScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 300))
        let document = FlippedView(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
        scrollView.documentView = document
        let hook = SidebarNSScrollHook()
        hook.pendingRestoreOffset = 640
        hook.expectedContentHeight = 900
        hook.scrollView = scrollView
        XCTAssertNil(hook.pendingRestoreOffset)
        XCTAssertEqual(try XCTUnwrap(hook.metrics).offset, 600, accuracy: 0.5, "clamped to the bottom, not the top")
    }

    /// B254: the selected row stays in view; when the saved offset hides it, it is centered.
    func testRestoredOffsetKeepsTheSelectedRowInView() {
        let metrics = SidebarScrollMetrics(offset: 0, contentHeight: 2000, viewportHeight: 300)
        XCTAssertEqual(SidebarNSScrollHook.restoredOffset(saved: 640, metrics: metrics, selectedRow: 700...741), 640)
        XCTAssertEqual(SidebarNSScrollHook.restoredOffset(saved: 640, metrics: metrics, selectedRow: nil), 640)
        XCTAssertEqual(SidebarNSScrollHook.restoredOffset(saved: 0, metrics: metrics, selectedRow: 1200...1241), 1070.5)
        XCTAssertEqual(SidebarNSScrollHook.restoredOffset(saved: 640, metrics: metrics, selectedRow: 100...141), 0)
        XCTAssertEqual(SidebarNSScrollHook.restoredOffset(saved: 5000, metrics: metrics, selectedRow: nil), 1700)
    }

    private final class FlippedView: NSView { override var isFlipped: Bool { true } }
}
