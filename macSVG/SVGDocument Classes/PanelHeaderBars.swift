//
//  PanelHeaderBars.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import SwiftUI

/// The bars with buttons of the panels of a document window.
/// Which buttons are on or chosen comes from the editing state, whoever sets it.
@MainActor
@objc(MacSVGPanelHeaderBars)
final class PanelHeaderBars: NSObject {
    /// The bar below the XML outline
    @objc static func makeOutlineBar(state: MacSVGEditorState, outline: any MacSVGOutlineEditing) -> NSView {
        FillingHostingView(rootView: OutlineHeaderBar(state: state) { [weak outline] action, button in
            switch action {
            case .add: outline?.addElementAction(nil)
            case .delete: outline?.deleteElementAction(nil)
            case .duplicate: outline?.duplicateElementAction(nil)
            case .group: outline?.addGroupElementAction(nil)
            case .editXML: outline?.editXMLTextAction(nil)
            case .info:
                if let button { outline?.selectedElementsInfoAction(button) }
            }
        })
    }

    /// The bar below the table of attributes
    @objc static func makeAttributesBar(state: MacSVGEditorState, table: any MacSVGAttributesTableEditing,
                                        window: any MacSVGAttributeHelpShowing) -> NSView {
        FillingHostingView(rootView: AttributesHeaderBar(
            state: state,
            add: { [weak table] in table?.addAttributeAction(nil) },
            delete: { [weak table] in table?.deleteAttributeAction(nil) },
            showHelp: { [weak window] in window?.showAttributeDocumentation(nil) }))
    }

    /// The two buttons above the tool palette, which show the tools or the list of SVG elements
    @objc static func makeToolsAndElementsSwitch(state: MacSVGEditorState, window: any MacSVGElementsPanelShowing) -> NSView {
        FillingHostingView(rootView: ToolsAndElementsSwitch(state: state) { [weak window] showElements in
            if showElements {
                window?.svgElementsButtonClicked(nil)
            } else {
                window?.svgToolsButtonClicked(nil)
            }
        })
    }
}

/// Fills its container, whatever size that has
final class FillingHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
        safeAreaRegions = []
        autoresizingMask = [.width, .height]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used in a XIB")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct OutlineHeaderBar: View {
    enum Action: CaseIterable {
        case add, delete, duplicate, group, editXML, info

        var title: String {
            switch self {
            case .add: "+"
            case .delete: "-"
            case .duplicate: "++"
            case .group: "<g>"
            case .editXML: "<…>"
            case .info: "𝒾"
            }
        }

        var name: String {
            switch self {
            case .add: "Add Element"
            case .delete: "Delete Element"
            case .duplicate: "Duplicate Element"
            case .group: "Add Group Element"
            case .editXML: "Edit XML Text"
            case .info: "Selected Elements Info"
            }
        }
    }

    let state: MacSVGEditorState
    let perform: (Action, NSView?) -> Void
    @State private var infoAnchor = PopoverAnchor()

    var body: some View {
        HStack(spacing: 0) {
            ForEach(state.isViewOnly ? [.info] : Action.allCases, id: \.self) { action in
                HeaderBarButton(title: action.title, name: action.name, width: 30) { perform(action, infoAnchor.view) }
                    .background { if action == .info { PopoverAnchorView(anchor: infoAnchor) } }
                    // without a selection, a new group goes at the end of the drawing
                    .disabled(action != .group && !state.outlineHasSelection)
            }
        }
        .padding(EdgeInsets(top: 3, leading: 1, bottom: 2, trailing: 0))
        .headerBarBackground()
    }
}

private struct AttributesHeaderBar: View {
    let state: MacSVGEditorState
    let add: () -> Void
    let delete: () -> Void
    let showHelp: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if !state.isViewOnly {
                HeaderBarButton(title: "+", name: "Add Attribute", width: 32, action: add)
                HeaderBarButton(title: "-", name: "Delete Attribute", width: 32, action: delete)
            }
            Spacer(minLength: 0)
            Button(action: showHelp) {
                Text("Help").frame(maxWidth: .infinity)
            }
            .controlSize(.small)
            .frame(width: 79)
            .disabled(!state.attributeHelpEnabled)
        }
        .padding(EdgeInsets(top: 4, leading: 11, bottom: 1, trailing: 2))
        .headerBarBackground()
    }
}

private struct ToolsAndElementsSwitch: View {
    let state: MacSVGEditorState
    let show: (_ elements: Bool) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("Tools", showsElements: false)
            if !state.isViewOnly { button("Elements", showsElements: true) }
        }
    }

    private func button(_ title: String, showsElements: Bool) -> some View {
        let isChosen = state.elementsPanelShown == showsElements
        return Button(title) { show(showsElements) }
            .buttonStyle(HeaderBarButtonStyle(isChosen: isChosen))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

private struct HeaderBarButton: View {
    let title: String
    let name: String
    let width: CGFloat
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(HeaderBarButtonStyle())
            .frame(width: width, height: 21)
            .help(name)
            .accessibilityLabel(name)
    }
}

/// A flat button with a border that fills its frame, darker when it is chosen or pressed
private struct HeaderBarButtonStyle: ButtonStyle {
    var isChosen = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let isDark = isChosen != configuration.isPressed
        configuration.label
            .font(.system(size: 11))
            .opacity(isEnabled ? 1 : 0.55)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [Color(white: isDark ? 0.83 : 0.98), Color(white: isDark ? 0.775 : 0.96)],
                                       startPoint: .top, endPoint: .bottom))
            .border(Color(white: 0.69))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.5)
    }
}

private extension View {
    /// The gray background of a bar, lighter in the middle
    func headerBarBackground() -> some View {
        let half = [0.7, 0.75, 0.8, 0.85].map { Color(nsColor: NSColor(calibratedRed: $0, green: $0, blue: $0, alpha: 1)) }
        return frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LinearGradient(colors: half + half.reversed(), startPoint: .top, endPoint: .bottom))
    }
}

/// Finds the place of a SwiftUI button for an NSPopover
private final class PopoverAnchor {
    weak var view: NSView?
}

private struct PopoverAnchorView: NSViewRepresentable {
    /// Flipped as an NSButton is, so that the bottom edge is maxY for both
    private final class FlippedAnchorView: NSView {
        override var isFlipped: Bool { true }
    }

    let anchor: PopoverAnchor

    func makeNSView(context: Context) -> NSView {
        let view = FlippedAnchorView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
