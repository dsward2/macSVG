//
//  OutlinePaneController.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// The pane of a document window with the XML outline, its search field and the bar with buttons below it.
///
/// It only loads the views, from OutlinePane.xib. The window controller connects them to the objects
/// that use them, in `setUpOutlinePane`. What the outline shows and does is in XMLOutlineController.
@objc(MacSVGOutlinePaneController)
final class OutlinePaneController: NSViewController {
    @IBOutlet private(set) var outlineView: NSOutlineView!
    @IBOutlet private(set) var visibleColumn: NSTableColumn!
    @IBOutlet private(set) var lockedColumn: NSTableColumn!
    @IBOutlet private(set) var searchField: NSSearchField!
    @IBOutlet private(set) var headerContainer: NSView!

    override var nibName: NSNib.Name? { "OutlinePane" }

    /// A missing connection would otherwise be a nil that Objective-C code ignores.
    override func viewDidLoad() {
        super.viewDidLoad()
        let outlets: [Any?] = [outlineView, visibleColumn, lockedColumn, searchField, headerContainer]
        precondition(outlets.allSatisfy { $0 != nil }, "OutlinePane.xib has an outlet that is not connected")
    }
}
