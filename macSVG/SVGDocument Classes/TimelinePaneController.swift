//
//  TimelinePaneController.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// The pane of a document window with the animation timeline: the current time and the list of animation
/// elements on the left, the ruler and the timeline on the right. The playback buttons are at the bottom,
/// beside the horizontal scroller, so that the left part can be narrow.
///
/// It only loads the views, from TimelinePane.xib. The window controller connects them to the objects
/// that use them, in `setUpTimelinePane`.
@objc(MacSVGTimelinePaneController)
final class TimelinePaneController: NSViewController {
    /// The height of the row with the playback buttons and the horizontal scroller. The list in the XIB ends above it.
    @objc static let bottomRowHeight: CGFloat = 22

    /// The current time, the list of animation elements and the buttons
    @IBOutlet private var labelsPart: NSView!
    /// The ruler and the timeline
    @IBOutlet private var timelinePart: NSView!
    private(set) lazy var splitViewController = PaneSplitViewController(sideBySide: true, [
        .init(controller: .holding(labelsPart), minimum: 190, holding: 260),
        .init(controller: .holding(timelinePart), minimum: 250)
    ])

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
        let outlets: [Any?] = [labelsPart, timelinePart, restartButton, playPauseButton, animateCheckbox, timeField,
                               labelsTable, timescaleView, timelineView]
        precondition(outlets.allSatisfy { $0 != nil }, "TimelinePane.xib has an outlet that is not connected")
        fill(with: splitViewController)

        placeTimeline()
        NotificationCenter.default.addObserver(self, selector: #selector(placeTimeline),
                                               name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
    }

    /// The timeline shows as much as the list beside it, so that both scroll to the same last row.
    /// A scroller that is always there is below that, in the bottom row.
    @objc private func placeTimeline() {
        guard let scrollView = timelineView.enclosingScrollView, let list = labelsTable.enclosingScrollView else { return }
        let isBelowRows = NSScroller.preferredScrollerStyle == .legacy
        let scrollerHeight = isBelowRows ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
        var frame = scrollView.frame
        let height = list.contentSize.height + scrollerHeight
        frame.origin.y = frame.maxY - height
        frame.size.height = height
        scrollView.frame = frame
    }
}
