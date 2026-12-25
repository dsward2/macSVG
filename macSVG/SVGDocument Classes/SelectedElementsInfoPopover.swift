//
//  SelectedElementsInfoPopover.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import SwiftUI

/// Shows how many elements are selected, and the bounds of all of them together.
@MainActor
@objc(MacSVGSelectedElementsInfoPopover)
final class SelectedElementsInfoPopover: NSObject {
    private let popover = NSPopover()

    /// Shows the selection as it is now. The popover closes at the next click outside it.
    @objc func show(for window: any MacSVGSelectionReading & MacSVGCanvasProviding, from button: NSView) {
        let count = window.selectedElementsArray.count
        let view = SelectedElementsInfoView(count: count, bounds: count > 0 ? window.canvas.boundsOfSelectedElements() : nil)
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
    }
}

private struct SelectedElementsInfoView: View {
    let count: Int
    let bounds: CGRect?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Selected items:")
                Text(String(count))
            }
            HStack(alignment: .top, spacing: 30) {
                column([("Left:", bounds?.minX), ("Right:", bounds?.maxX), ("Top:", bounds?.minY), ("Bottom:", bounds?.maxY)])
                column([("Width:", bounds?.width), ("Height:", bounds?.height), ("Center x:", bounds?.midX), ("Center y:", bounds?.midY)])
            }
        }
        .font(.system(size: 11))
        .padding(20)
        .fixedSize()
    }

    private func column(_ rows: [(title: String, value: CGFloat?)]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 5) {
            ForEach(rows, id: \.title) { row in
                GridRow {
                    Text(row.title)
                        .gridColumnAlignment(.trailing)
                    Text(row.value.map { String(format: "%f", $0) } ?? "--")
                        .frame(minWidth: 86, alignment: .leading)
                }
            }
        }
    }
}
