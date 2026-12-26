//
//  AttributesPaneController.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// The pane of a document window with the attributes of the selected element and, below them, one of the editors.
///
/// It only loads the views, from AttributesPane.xib. The window controller connects them to the objects
/// that use them, in `setUpAttributesPane`. EditorUIFrameController chooses the editor in `editorArea`.
@objc(MacSVGAttributesPaneController)
final class AttributesPaneController: NSViewController {
    /// The attributes table and its bar
    @IBOutlet private var tablePart: NSView!
    private(set) lazy var splitViewController = PaneSplitViewController(sideBySide: false, [
        .init(controller: .holding(editorArea.makeView()), minimum: 200),
        .init(controller: .holding(tablePart), minimum: 150)
    ])

    /// An XMLAttributesTableView
    @IBOutlet private(set) var attributesTable: NSTableView!
    @IBOutlet private(set) var headerContainer: NSView!
    /// The menu with editors and the editor
    @objc let editorArea = EditorArea()

    // The editors. The editor area shows one of them at a time.
    @IBOutlet private(set) var elementPlugInScrollView: NSScrollView!
    @IBOutlet private(set) var attributePlugInScrollView: NSScrollView!
    @IBOutlet private(set) var attributeEditorScrollView: NSScrollView!
    @IBOutlet private(set) var attributeEditorTextView: NSTextView!
    @IBOutlet private(set) var textEditorScrollView: NSScrollView!
    @IBOutlet private(set) var textEditorTextView: NSTextView!
    @IBOutlet private(set) var validAttributesScrollView: NSScrollView!
    @IBOutlet private(set) var validAttributesTable: NSTableView!

    override var nibName: NSNib.Name? { "AttributesPane" }

    /// A missing connection would otherwise be a nil that Objective-C code ignores.
    override func viewDidLoad() {
        super.viewDidLoad()
        let outlets: [Any?] = [
            tablePart, attributesTable, headerContainer, elementPlugInScrollView, attributePlugInScrollView,
            attributeEditorScrollView, attributeEditorTextView, textEditorScrollView, textEditorTextView,
            validAttributesScrollView, validAttributesTable
        ]
        precondition(outlets.allSatisfy { $0 != nil }, "AttributesPane.xib has an outlet that is not connected")
        fill(with: splitViewController)
    }
}
