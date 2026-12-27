//
//  ToolPalette.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import SwiftUI

/// The drawing tools of a document window. The palette shows the tool in the editing state, whoever sets it.
@MainActor
@objc(MacSVGToolPalette)
final class ToolPalette: NSObject {
    @objc static func makeView(state: MacSVGEditorState, window: any MacSVGToolModeChoosing) -> NSView {
        ToolPaletteHostingView(rootView: ToolPaletteView(state: state) { [weak window] tool in
            if let mode = tool.mode {
                window?.setToolMode(mode)
            } else {
                window?.transformToolButtonAction(nil)
            }
        })
    }
}

/// A click chooses a tool also when it brings the window to the front.
private final class ToolPaletteHostingView: NSHostingView<ToolPaletteView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct ToolPaletteTool: Identifiable {
    let name: String
    /// Nil for the Transform tool, which has no mode of its own: it works in the plug-in mode.
    let mode: UInt?
    let icon: Int
    var hint: String?

    var id: String { name }

    /// Whether it changes nothing, so that it is also there in a window that is only for viewing
    var isForViewing: Bool { mode.map(MacSVGIsViewingToolMode) ?? false }

    init(_ name: String, _ mode: Int32?, icon: Int, hint: String? = nil) {
        self.name = name
        self.mode = mode.map { UInt($0) }
        self.icon = icon
        self.hint = hint
    }

    /// As they are placed in the palette. The icon numbers are those of MacSVGIconButton.
    static let rows: [[ToolPaletteTool]] = [
        [ToolPaletteTool("Arrow Cursor", toolModeArrowCursor, icon: 0),
         ToolPaletteTool("Rect Tool", toolModeRect, icon: 1),
         ToolPaletteTool("Circle Tool", toolModeCircle, icon: 2),
         ToolPaletteTool("Ellipse Tool", toolModeEllipse, icon: 3)],
        [ToolPaletteTool("Crosshair Cursor", toolModeCrosshairCursor, icon: 4),
         ToolPaletteTool("Polyline Tool", toolModePolyline, icon: 5),
         ToolPaletteTool("Polygon Tool", toolModePolygon, icon: 6),
         ToolPaletteTool("Line Tool", toolModeLine, icon: 7)],
        [ToolPaletteTool("Plugin Tool", toolModePlugin, icon: 8),
         ToolPaletteTool("Text Tool", toolModeText, icon: 9),
         ToolPaletteTool("Image Tool", toolModeImage, icon: 10),
         ToolPaletteTool("Path Tool", toolModePath, icon: 11)],
        [ToolPaletteTool("Magnifier Tool", toolModeMagnifier, icon: 18, hint: "click to zoom in, Option-click to zoom out"),
         ToolPaletteTool("Hand Tool", toolModeHand, icon: 19, hint: "drag to move the view"),
         ToolPaletteTool("Freehand Tool", toolModeFreehand, icon: 20, hint: "drag to draw a smooth curve"),
         ToolPaletteTool("Transform Tool", nil, icon: 12, hint: "edit the transform attribute of the selected element")]
    ]
}

private struct ToolPaletteView: View {
    let state: MacSVGEditorState
    let choose: (ToolPaletteTool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.first!.id) { row in
                HStack(spacing: 0) {
                    ForEach(row) { tool in button(for: tool) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: state.isViewOnly ? .topLeading : .center)
    }

    private var rows: [[ToolPaletteTool]] {
        state.isViewOnly ? [ToolPaletteTool.rows.joined().filter(\.isForViewing)] : ToolPaletteTool.rows
    }

    private func button(for tool: ToolPaletteTool) -> some View {
        let isChosen = isChosen(tool)
        return Button { choose(tool) } label: {
            Image(nsImage: ToolPaletteIcons.image(icon(of: tool)))
        }
        .buttonStyle(ToolPaletteButtonStyle(isChosen: isChosen))
        .help([tool.name, tool.hint].compactMap { $0 }.joined(separator: ": "))
        .accessibilityLabel(tool.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func isChosen(_ tool: ToolPaletteTool) -> Bool {
        guard let mode = tool.mode else { return state.transformToolActive }
        return state.toolMode == mode && !state.transformToolActive
    }

    /// The Transform tool shows what it does now: icons 13 to 17 are translate, scale, rotate, skewX and skewY.
    private func icon(of tool: ToolPaletteTool) -> Int {
        tool.mode == nil ? tool.icon + state.transformToolMode : tool.icon
    }
}

/// A flat cell with a border, darker for the chosen tool
private struct ToolPaletteButtonStyle: ButtonStyle {
    static let size = CGSize(width: 47, height: 34)
    let isChosen: Bool

    func makeBody(configuration: Configuration) -> some View {
        let isDark = isChosen != configuration.isPressed
        configuration.label
            .frame(width: Self.size.width, height: Self.size.height)
            .background(LinearGradient(colors: [Color(white: isDark ? 0.77 : 0.89), Color(white: isDark ? 0.86 : 0.97)],
                                       startPoint: .top, endPoint: .bottom))
            .border(Color(white: 0.69))
            .contentShape(Rectangle())
    }
}

/// The icons are drawings, so they are sharp at every scale. Each is made once.
@MainActor
private enum ToolPaletteIcons {
    private static var images: [Int: NSImage] = [:]

    static func image(_ icon: Int) -> NSImage {
        if let image = images[icon] { return image }
        let image = MacSVGIconButton.image(ofIcon: icon, size: ToolPaletteButtonStyle.size)
        images[icon] = image
        return image
    }
}
