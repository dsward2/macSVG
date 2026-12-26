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
/// that use them, in `setUpAttributesPane`. EditorUIFrameController puts one editor view at a time in `editorFrame`.
@objc(MacSVGAttributesPaneController)
final class AttributesPaneController: NSViewController {
    /// The menu with editors and the editor
    @IBOutlet private var editorPart: NSView!
    /// The attributes table and its bar
    @IBOutlet private var tablePart: NSView!
    private(set) lazy var splitViewController = PaneSplitViewController(sideBySide: false, [
        .init(controller: .holding(editorPart), minimum: 200),
        .init(controller: .holding(tablePart), minimum: 150)
    ])

    /// An XMLAttributesTableView
    @IBOutlet private(set) var attributesTable: NSTableView!
    @IBOutlet private(set) var headerContainer: NSView!
    @IBOutlet private(set) var editorPopUpButton: NSPopUpButton!
    @IBOutlet private(set) var editorFrame: NSView!

    // The editors with plug-ins
    @IBOutlet private(set) var elementPlugInView: NSView!
    @IBOutlet private(set) var elementPlugInScrollView: NSScrollView!
    @IBOutlet private(set) var attributePlugInView: NSView!
    @IBOutlet private(set) var attributePlugInScrollView: NSScrollView!

    // The Attribute Editor
    @IBOutlet private(set) var attributeEditorView: NSView!
    @IBOutlet private(set) var attributeEditorTextView: NSTextView!
    @IBOutlet private(set) var attributeEditorSaveButton: NSButton!
    @IBOutlet private(set) var attributeEditorRevertButton: NSButton!

    // The Text Content Editor
    @IBOutlet private(set) var textEditorView: NSView!
    @IBOutlet private(set) var textEditorTextView: NSTextView!
    @IBOutlet private(set) var textEditorSaveButton: NSButton!
    @IBOutlet private(set) var textEditorRevertButton: NSButton!

    // The Valid Attributes
    @IBOutlet private(set) var validAttributesView: NSView!
    @IBOutlet private(set) var validAttributesTable: NSTableView!

    override var nibName: NSNib.Name? { "AttributesPane" }

    /// A missing connection would otherwise be a nil that Objective-C code ignores.
    override func viewDidLoad() {
        super.viewDidLoad()
        let outlets: [Any?] = [
            editorPart, tablePart, attributesTable, headerContainer, editorPopUpButton, editorFrame, elementPlugInView,
            elementPlugInScrollView, attributePlugInView, attributePlugInScrollView, attributeEditorView,
            attributeEditorTextView, attributeEditorSaveButton, attributeEditorRevertButton,
            textEditorView, textEditorTextView, textEditorSaveButton, textEditorRevertButton,
            validAttributesView, validAttributesTable
        ]
        precondition(outlets.allSatisfy { $0 != nil }, "AttributesPane.xib has an outlet that is not connected")
        fill(with: splitViewController)
    }
}
