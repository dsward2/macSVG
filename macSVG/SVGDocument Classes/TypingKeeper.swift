//
//  TypingKeeper.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// Knows in which field of a document window someone is typing, so that the text can stay when the edits of others
/// fill the fields again. Also for the fields in popovers.
@MainActor
@objc(MacSVGTypingKeeper)
final class TypingKeeper: NSObject {
    /// The field in which something was typed that is not applied yet, and its value before that
    private weak var typedField: NSTextField?
    private var valueBefore = ""
    private var firstResponderObservation: NSKeyValueObservation?

    @objc override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(didBegin), name: NSControl.textDidBeginEditingNotification, object: nil)
        center.addObserver(self, selector: #selector(didEnd), name: NSControl.textDidEndEditingNotification, object: nil)
    }

    @objc private func didBegin(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field !== typedField else { return }
        // The cell still has the old value. The field itself would already return what is typed.
        remember(field, valueBefore: field.cell?.stringValue ?? "")
    }

    @objc private func didEnd(_ notification: Notification) {
        if notification.object as? NSTextField === typedField { forget() }
    }

    /// The Esc key and abortEditing end editing without a notification, but the field is not the first responder anymore.
    private func remember(_ field: NSTextField, valueBefore: String) {
        typedField = field
        self.valueBefore = valueBefore
        firstResponderObservation = field.window?.observe(\.firstResponder) { [weak self] _, _ in
            MainActor.assumeIsolated {
                if self?.typedField?.currentEditor() == nil { self?.forget() }
            }
        }
    }

    private func forget() {
        typedField = nil
        firstResponderObservation = nil
    }

    /// Whether someone has typed in the field and not finished
    @objc(hasTypingInField:)
    func hasTyping(in field: NSTextField) -> Bool {
        field === typedField && field.currentEditor() != nil
    }

    /// Call this before the fields change. Nil if the insertion point is not in a field.
    @objc(typingInWindow:)
    func typing(in window: NSWindow?) -> Typing? {
        guard let window else { return nil }
        for window in [window] + (window.childWindows ?? []) {
            if let editor = window.firstResponder as? NSTextView, editor.isFieldEditor, let field = editor.delegate as? NSTextField {
                return Typing(field, editor, in: window, valueBefore: hasTyping(in: field) ? valueBefore : nil)
            }
        }
        return nil
    }

    /// Puts the text and the insertion point back if they are gone.
    @objc(restoreTyping:)
    func restore(_ typing: Typing) -> TypingResult {
        guard !typing.isUntouched else { return .kept }
        guard let field = typing.fieldNow else { return typing.valueBefore == nil ? .kept : .lost }
        let value = field.currentEditor()?.string ?? field.stringValue
        if field.currentEditor() == nil { typing.window.makeFirstResponder(field) }
        guard let valueBefore = typing.valueBefore, let editor = field.currentEditor() else { return .kept }
        editor.string = typing.text
        editor.selectedRange = typing.selection
        remember(field, valueBefore: value)
        return value == valueBefore || value == typing.text ? .kept : .valueChanged
    }
}

@objc(MacSVGTypingResult)
enum TypingResult: Int {
    case kept
    /// The text is still there, but someone else has changed the same value.
    case valueChanged
    /// There is no such field anymore.
    case lost
}

/// A field with the insertion point, as it was before a change
@MainActor
@objc(MacSVGTyping)
final class Typing: NSObject {
    fileprivate let window: NSWindow
    fileprivate let selection: NSRange
    /// Nil if nothing was typed
    fileprivate let valueBefore: String?
    @objc let field: NSTextField
    @objc let text: String
    @objc var hasTypedText: Bool { valueBefore != nil }
    private let cell: TableCell?

    fileprivate init(_ field: NSTextField, _ editor: NSTextView, in window: NSWindow, valueBefore: String?) {
        self.field = field
        self.window = window
        self.valueBefore = valueBefore
        text = editor.string
        selection = editor.selectedRange()
        cell = TableCell(field)
    }

    @objc var isUntouched: Bool { field.window === window && field.currentEditor()?.string == text }

    /// A table makes other fields when it loads its rows again.
    fileprivate var fieldNow: NSTextField? {
        if let cell { return cell.fieldNow }
        return field.window === window && !field.isHiddenOrHasHiddenAncestor ? field : nil
    }

    private struct TableCell {
        let table: NSTableView
        let row: Int
        let column: Int
        let rowCount: Int
        let otherTexts: [String]

        @MainActor init?(_ field: NSTextField) {
            var view = field.superview
            while let next = view, !(next is NSTableView) { view = next.superview }
            guard let table = view as? NSTableView, table.row(for: field) >= 0, table.column(for: field) >= 0 else { return nil }
            self.table = table
            row = table.row(for: field)
            column = table.column(for: field)
            rowCount = table.numberOfRows
            otherTexts = Self.texts(of: table, row: row, except: column)
        }

        /// Others can add and delete rows, so the row is the one with the same texts beside the field. The other
        /// columns, such as the number of the row, do not matter.
        @MainActor var fieldNow: NSTextField? {
            guard table.window != nil else { return nil }
            let rows = (0..<table.numberOfRows).filter { Self.texts(of: table, row: $0, except: column) == otherTexts }
            let isSameList = table.numberOfRows == rowCount
            // Nothing beside the field tells the rows apart
            if otherTexts.isEmpty && !isSameList { return nil }
            let row = isSameList && (rows.isEmpty || rows.contains(row)) ? row : rows.count == 1 ? rows[0] : -1
            return row < 0 ? nil : Self.field(in: table, column: column, row: row)
        }

        @MainActor private static func field(in table: NSTableView, column: Int, row: Int) -> NSTextField? {
            let view = table.view(atColumn: column, row: row, makeIfNecessary: true)
            return view as? NSTextField ?? (view as? NSTableCellView)?.textField
        }

        @MainActor private static func texts(of table: NSTableView, row: Int, except column: Int) -> [String] {
            (0..<table.numberOfColumns).filter { $0 != column }
                .compactMap { field(in: table, column: $0, row: row) }.filter(\.isEditable).map(\.stringValue)
        }
    }
}
