//
//  TimelinePaneController.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// The pane of a document window with the animation timeline: the buttons, the current time and the
/// list of animation elements on the left, the ruler and the timeline on the right.
///
/// It only loads the views, from TimelinePane.xib. The window controller connects them to the objects
/// that use them, in `setUpTimelinePane`.
@objc(MacSVGTimelinePaneController)
final class TimelinePaneController: NSViewController {
    @IBOutlet private(set) var splitView: NSSplitView!
    @IBOutlet private(set) var restartButton: NSButton!
    @IBOutlet private(set) var playPauseButton: NSButton!
    @IBOutlet private(set) var animateCheckbox: NSButton!
    @IBOutlet private(set) var timeField: NSTextField!
    @IBOutlet private(set) var labelsTable: NSTableView!
    /// An AnimationTimescaleView
    @IBOutlet private(set) var timescaleView: NSView!
    /// An AnimationTimelineView
    @IBOutlet private(set) var timelineView: NSView!

    override var nibName: NSNib.Name? { "TimelinePane" }

    /// A missing connection would otherwise be a nil that Objective-C code ignores.
    override func viewDidLoad() {
        super.viewDidLoad()
        let outlets: [Any?] = [splitView, restartButton, playPauseButton, animateCheckbox, timeField,
                               labelsTable, timescaleView, timelineView]
        precondition(outlets.allSatisfy { $0 != nil }, "TimelinePane.xib has an outlet that is not connected")
    }
}
