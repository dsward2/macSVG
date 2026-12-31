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
        searchField.isHidden = true
        searchField.delegate = self
        searchField.placeholderString = "Find in outline"
    }

    // MARK: Find

    /// The search must not take the focus away while someone types in it.
    @objc var isSearching: Bool { searchField.currentEditor() != nil }

    /// How far the outline reaches above the pane without the search field, as in the XIB
    private var outlineOverlap: CGFloat = 0

    /// Shows the search field above the outline, ready for typing.
    @objc func showSearchField() {
        if searchField.isHidden, let scrollView = outlineView.enclosingScrollView {
            let top = view.bounds.maxY
            outlineOverlap = scrollView.frame.maxY - top
            scrollView.frame.size.height = top - 25 - scrollView.frame.minY
            searchField.frame = NSRect(x: 2, y: top - 22, width: view.bounds.width - 4, height: 19)
            searchField.isHidden = false
        }
        view.window?.makeFirstResponder(searchField)
    }

    private func hideSearchField() {
        guard !searchField.isHidden, let scrollView = outlineView.enclosingScrollView else { return }
        searchField.isHidden = true
        scrollView.frame.size.height = view.bounds.maxY + outlineOverlap - scrollView.frame.minY
    }
}

extension OutlinePaneController: NSSearchFieldDelegate {
    /// Escape closes the search and keeps what it found selected.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        searchField.abortEditing()
        searchField.stringValue = ""
        hideSearchField()
        view.window?.makeFirstResponder(outlineView)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        // later, because Find… can also end the editing just to begin it again
        DispatchQueue.main.async { [weak self] in
            guard let self, !isSearching, searchField.stringValue.isEmpty else { return }
            hideSearchField()
        }
    }
}
