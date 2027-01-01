//
//  DocumentSplitViews.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// Tells its controller which divider moves.
private final class PaneSplitView: NSSplitView {
    var moving: (_ divider: Int?) -> Void = { _ in }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let distances = arrangedSubviews.dropLast().map {
            abs(isVertical ? $0.frame.maxX - point.x : (isFlipped ? $0.frame.maxY : $0.frame.minY) - point.y)
        }
        moving(distances.indices.min { distances[$0] < distances[$1] })
        super.mouseDown(with: event)    // returns when the mouse button is up
        moving(nil)
    }

    override func setPosition(_ position: CGFloat, ofDividerAt dividerIndex: Int) {
        moving(dividerIndex)
        super.setPosition(position, ofDividerAt: dividerIndex)
        window?.contentView?.layoutSubtreeIfNeeded()
        moving(nil)
    }
}

/// Some panes next to each other or above each other, with dividers the user can move. No pane can be closed.
final class PaneSplitViewController: NSSplitViewController {
    struct Pane {
        let controller: NSViewController
        /// The smallest width or height, for dragging and for resizing the window
        let minimum: CGFloat
        /// When the window changes size, the pane with the lowest number takes the change.
        /// Panes with the same number share it.
        var holding: Float = 250
        /// Keeps its size while other dividers are dragged. Without this, a divider that reaches its limit pushes
        /// the next ones, also those of the split views around it.
        var isFirm = false
    }

    private let panes: [Pane]

    init(sideBySide: Bool, _ panes: [Pane]) {
        self.panes = panes
        super.init(nibName: nil, bundle: nil)
        let paneSplitView = PaneSplitView()
        paneSplitView.moving = { [weak self] divider in self?.setHoldingPriorities(moving: divider) }
        splitView = paneSplitView
        splitView.isVertical = sideBySide
        splitView.dividerStyle = .thin
        for pane in panes {
            let item = NSSplitViewItem(viewController: pane.controller)
            item.minimumThickness = pane.minimum
            item.canCollapse = false
            addSplitViewItem(item)
        }
        setHoldingPriorities(moving: nil)
    }

    private func setHoldingPriorities(moving divider: Int?) {
        for (index, pane) in panes.enumerated() {
            let isNextToDivider = divider.map { index == $0 || index == $0 + 1 } ?? false
            let isFirm = pane.isFirm && !isNextToDivider
            let priority = isFirm ? NSLayoutConstraint.Priority.dragThatCannotResizeWindow.rawValue + 5 : pane.holding
            splitViewItems[index].holdingPriority = NSLayoutConstraint.Priority(priority)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used in a XIB")
    }
}

extension NSViewController {
    /// A controller for a view that another XIB already loaded
    static func holding(_ view: NSView) -> NSViewController {
        let controller = NSViewController()
        controller.view = view
        return controller
    }

    /// Fills the view of this controller with the view of `child`.
    func fill(with child: NSViewController) {
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.width, .height]
        view.addSubview(child.view)
    }
}

/// The five split views of a document window: where each pane is, how small it can be, and which pane takes the
/// change when the window is resized. The positions of the dividers are remembered for the next window.
@MainActor
@objc(MacSVGDocumentSplitViews)
final class DocumentSplitViews: NSObject {
    /// Everything above the timeline, and the timeline
    let window: PaneSplitViewController
    /// Tools and outline, canvas, attributes
    let columns: PaneSplitViewController
    /// The tools above the outline
    let left: PaneSplitViewController
    private let attributes: PaneSplitViewController
    private let timeline: PaneSplitViewController

    @objc init(tools: NSView, outline: OutlinePaneController, canvas: CanvasPaneController,
               attributes attributesPane: AttributesPaneController, timeline timelinePane: TimelinePaneController) {
        left = PaneSplitViewController(sideBySide: false, [
            .init(controller: .holding(tools), minimum: 251, holding: 298),
            .init(controller: outline, minimum: 150, holding: 183)
        ])
        columns = PaneSplitViewController(sideBySide: true, [
            .init(controller: left, minimum: 188, holding: 390, isFirm: true),
            .init(controller: canvas, minimum: 150, holding: 222),
            .init(controller: attributesPane, minimum: 250, holding: 260, isFirm: true)
        ])
        window = PaneSplitViewController(sideBySide: false, [
            .init(controller: columns, minimum: 430),
            .init(controller: timelinePane, minimum: 100, holding: 260, isFirm: true)
        ])
        attributes = attributesPane.splitViewController
        timeline = timelinePane.splitViewController
        super.init()
    }

    /// Puts the panes in the window, each with its first size.
    @objc(placeInView:)
    func place(in contentView: NSView) {
        window.view.frame = contentView.bounds
        window.view.autoresizingMask = [.width, .height]
        contentView.addSubview(window.view)
        contentView.layoutSubtreeIfNeeded()

        // from the outside in, because a divider can only be placed in a view that has its size
        window.splitView.setPosition(contentView.bounds.height - 162, ofDividerAt: 0)
        columns.splitView.setPosition(191, ofDividerAt: 0)
        columns.splitView.setPosition(contentView.bounds.width - 288, ofDividerAt: 1)
        left.splitView.setPosition(251, ofDividerAt: 0)
        attributes.splitView.setPosition(332, ofDividerAt: 0)
        timeline.splitView.setPosition(190, ofDividerAt: 0)
    }

    /// The left part of the timeline must have room for its buttons.
    @objc func setTimelineLabelsMinimumWidth(_ width: CGFloat) {
        timeline.splitViewItems[0].minimumThickness = width
        timeline.view.window?.contentView?.layoutSubtreeIfNeeded()
    }

    /// Moves the dividers to where they were last, and remembers from now on where they are.
    /// "Timeline" was the name while the playback buttons needed a wide list.
    @objc func rememberPositions() {
        for (controller, name) in [(window, "Window"), (columns, "Columns"), (left, "Left"),
                                   (attributes, "Attributes"), (timeline, "Timeline List")] {
            controller.splitView.autosaveName = "Document \(name)"
            controller.view.window?.contentView?.layoutSubtreeIfNeeded()
        }
    }
}
