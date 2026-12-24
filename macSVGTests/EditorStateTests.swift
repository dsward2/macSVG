//
//  EditorStateTests.swift
//  macSVGTests
//

import Observation
import XCTest

final class EditorStateTests: XCTestCase {
    @MainActor
    func testNewWindow() {
        let state = MacSVGEditorState()
        XCTAssertEqual(state.toolMode, UInt(toolModeArrowCursor))
        XCTAssertEqual(state.pathMode, "Cubic Curve")
        XCTAssertEqual(state.zoomFactor, 1)
        XCTAssertEqual(state.selectedElementIDs, [])
        XCTAssertFalse(state.animationEnabled)
        XCTAssertFalse(state.animationPaused)
    }

    /// A SwiftUI view is updated in the same way.
    @MainActor
    func testChangesFromObjectiveCAreObserved() {
        let state = MacSVGEditorState()
        let changes: [(String, () -> Void)] = [
            ("toolMode", { state.setValue(5, forKey: "toolMode") }),
            ("zoomFactor", { state.setValue(2, forKey: "zoomFactor") }),
            ("animationPaused", { state.setValue(true, forKey: "animationPaused") }),
            ("selectedElementIDs", { state.perform(NSSelectorFromString("addSelectedElementID:"), with: "A") }),
        ]
        for (name, change) in changes {
            nonisolated(unsafe) var observed = false
            withObservationTracking {
                _ = (state.toolMode, state.zoomFactor, state.animationPaused, state.selectedElementIDs)
            } onChange: {
                observed = true
            }
            change()
            XCTAssertTrue(observed, name)
        }
        XCTAssertEqual(state.toolMode, 5)
        XCTAssertEqual(state.selectedElementIDs, ["A"])
    }

    func testTimelineRow() throws {
        let row = AnimationTimelineElement()
        XCTAssertEqual(row.earliestBeginSeconds, 0)
        row.addTimespan(atBegin: 3, dur: 2, colorIndex: 1, pixelPerSecond: 100, frameRect: .zero, rowIndex: 2)
        row.addTimespan(atBegin: 1, dur: 4, colorIndex: 0, pixelPerSecond: 100, frameRect: .zero, rowIndex: 2)
        XCTAssertEqual(row.earliestBeginSeconds, 1)
        XCTAssertEqual(row.earliestDurationSeconds, 4)
        let bar = try XCTUnwrap(row.animationTimespanArray[0] as? AnimationTimespan)
        XCTAssertEqual(bar.timelineRect, NSRect(x: 300, y: 48, width: 200, height: 24))
    }
}
