//
//  EditorArea.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import Observation
import SwiftUI

/// The upper part of the attributes pane: the menu with editors, the chosen editor and, for the editors
/// with a text view, the buttons to save and revert.
///
/// EditorUIFrameController fills the menu and decides which editor is shown. The editors themselves,
/// such as the element helper with its plug-in, are AppKit views. They are put in place at once and not with
/// the next SwiftUI update, because the code that shows an editor goes on to scroll and fill it.
@MainActor
@Observable
@objc(MacSVGEditorArea)
final class EditorArea: NSObject {
    fileprivate struct MenuItem: Identifiable {
        let id: Int
        let title: String
        let isEnabled: Bool
    }

    fileprivate private(set) var menuItems: [MenuItem] = []
    /// The index of the chosen editor in the menu, or -1
    @objc private(set) var indexOfSelectedItem = -1
    /// The editor whose text can be saved and reverted, while it is shown
    fileprivate private(set) weak var textEditor: (any MacSVGTextEditing)?

    /// Shows a note in place of the editors
    @objc var isViewOnly = false

    /// A line below the editor
    fileprivate private(set) var notice: Notice?

    fileprivate struct Notice {
        let text: String
        /// What was typed for something that is gone
        let typedText: String?
    }

    /// Called when someone chooses an editor in the menu
    @ObservationIgnored @objc var editorWasChosen: (() -> Void)?
    @ObservationIgnored fileprivate let editorFrame = EditorFrameView()

    // MARK: The menu

    @objc var titleOfSelectedItem: String? {
        menuItems.indices.contains(indexOfSelectedItem) ? menuItems[indexOfSelectedItem].title : nil
    }

    @objc var itemTitles: [String] { menuItems.map(\.title) }

    /// Replaces the menu, and selects its first item.
    @objc func setItemTitles(_ titles: [String], enabled: Bool) {
        menuItems = titles.enumerated().map { MenuItem(id: $0.offset, title: $0.element, isEnabled: enabled) }
        indexOfSelectedItem = titles.isEmpty ? -1 : 0
    }

    /// Selects nothing if there is no such item.
    @objc func selectItem(withTitle title: String?) {
        indexOfSelectedItem = menuItems.first { $0.title == title }?.id ?? -1
    }

    /// Does the same as choosing an item in the menu.
    @objc func chooseItem(at index: Int) {
        guard menuItems.indices.contains(index) else { return }
        indexOfSelectedItem = index
        editorWasChosen?()
    }

    // MARK: The editor

    @objc var isShowingEditor: Bool { editorFrame.editor != nil }

    @objc(isShowingEditor:)
    func isShowing(_ editor: NSView) -> Bool { editorFrame.editor === editor }

    /// Shows an editor in place of the present one. Pass `textEditor` if it has text to save.
    @objc func showEditor(_ editor: NSView, textEditor: (any MacSVGTextEditing)?) {
        self.textEditor = textEditor
        editorFrame.editor = editor
    }

    /// Does nothing if another editor is shown.
    @objc func hideEditor(_ editor: NSView) {
        guard isShowing(editor) else { return }
        textEditor = nil
        editorFrame.editor = nil
    }

    // MARK: The notice

    /// Pass what was typed if it has no place anymore, to offer to copy it.
    @objc func showNotice(_ text: String, typedText: String?) {
        guard notice?.text != text || notice?.typedText != typedText else { return }
        notice = Notice(text: text, typedText: typedText)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
    }

    /// Typed text that can only be copied stays until someone closes the notice.
    @objc func hideNoticeAboutValue() {
        if notice?.typedText == nil { notice = nil }
    }

    @objc var noticeText: String? { notice?.text }

    @objc func copyTypedText() {
        guard let text = notice?.typedText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc func closeNotice() { notice = nil }

    func makeView() -> NSView {
        FillingHostingView(rootView: EditorAreaView(area: self))
    }
}

/// Holds one editor, and gives it all of its space.
private final class EditorFrameView: NSView {
    var editor: NSView? {
        didSet {
            guard editor !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let editor {
                editor.frame = bounds
                addSubview(editor)
            }
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        editor?.frame = bounds
    }
}

private struct EditorAreaView: View {
    let area: EditorArea

    var body: some View {
        if area.isViewOnly {
            ContentUnavailableView("View Only", systemImage: "eye",
                                   description: Text("The owner of this document lets you look at it, but not change it."))
        } else {
            VStack(spacing: 0) {
                EditorMenu(area: area)
                EditorFrame(view: area.editorFrame)
                if let textEditor = area.textEditor {
                    SaveAndRevertButtons(textEditor: textEditor)
                }
                if let notice = area.notice {
                    NoticeLine(area: area, notice: notice)
                }
            }
        }
    }
}

private struct NoticeLine: View {
    let area: EditorArea
    let notice: EditorArea.Notice

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "person.2.fill").foregroundStyle(.secondary).accessibilityHidden(true)
            Text(notice.text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let typedText = notice.typedText {
                Button("Copy My Text") { area.copyTypedText() }.help(typedText)
            }
            Button { area.closeNotice() } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Close")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.yellow.opacity(0.18))
    }
}

private struct EditorMenu: View {
    let area: EditorArea

    var body: some View {
        Picker("Editor", selection: Binding { area.indexOfSelectedItem } set: { area.chooseItem(at: $0) }) {
            ForEach(area.menuItems) { item in
                Text(item.title).tag(item.id).selectionDisabled(!item.isEnabled)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fillingWidth()
        .padding(.leading, buttonsFillTheirFrame ? 18 : 20)
        .padding(.trailing, buttonsFillTheirFrame ? 17 : 20)
        .disabled(!area.menuItems.contains(where: \.isEnabled))
        .offset(y: -2)
        .frame(height: 30)
    }
}

private struct SaveAndRevertButtons: View {
    let textEditor: any MacSVGTextEditing

    var body: some View {
        // the space around the buttons that AppKit has always kept for their shadows on older systems
        let margin: CGFloat = buttonsFillTheirFrame ? 0 : 7
        HStack(spacing: 0) {
            Button { [weak textEditor] in textEditor?.saveChangesButtonAction(nil) } label: {
                Text("Save Changes").frame(maxWidth: .infinity)
            }
            .fillingWidth()
            .padding(.horizontal, margin)
            .frame(width: 127)
            Button { [weak textEditor] in textEditor?.revertButtonAction(nil) } label: {
                Text("Revert").frame(maxWidth: .infinity)
            }
            .fillingWidth()
            .padding(.horizontal, margin)
            .frame(width: 80)
            .padding(.leading, 51)
            Spacer(minLength: 0)
        }
        .padding(.leading, 14)
        .frame(height: 32)
    }
}

/// Buttons are drawn up to the edge of their frame from macOS 26 on.
private let buttonsFillTheirFrame = if #available(macOS 26, *) { true } else { false }

private struct EditorFrame: NSViewRepresentable {
    let view: EditorFrameView

    func makeNSView(context: Context) -> EditorFrameView { view }
    func updateNSView(_ view: EditorFrameView, context: Context) {}
}

private extension View {
    /// Menus and buttons are as wide as their title from macOS 26 on, unless they are told otherwise.
    @ViewBuilder func fillingWidth() -> some View {
        if #available(macOS 26, *) {
            buttonSizing(.flexible).frame(maxWidth: .infinity)
        } else {
            frame(maxWidth: .infinity)
        }
    }
}
