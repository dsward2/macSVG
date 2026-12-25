//
//  ToolSettingsPopover.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import SwiftUI

/// Edits the tool settings of a document window. Every change applies to the settings at once; Done also shows them on the canvas.
@MainActor
@objc(MacSVGToolSettingsPopover)
final class ToolSettingsPopover: NSObject {
    private let popover = NSPopover()

    @objc init(settings: ToolSettings, window: any MacSVGToolSettingsHosting) {
        super.init()
        // One view for all openings, so that it stays on the tab the user chose
        let view = ToolSettingsView(settings: settings) { [weak window] in window?.toolSettingsDidFinish(nil) }
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        popover.behavior = .transient
    }

    @objc func show(from button: NSView) {
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxX)
    }

    @objc func close() {
        popover.performClose(nil)
    }
}

private struct ToolSettingsView: View {
    @Bindable var settings: ToolSettings
    let finish: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text("Tool Settings")
                .bold()
                .accessibilityAddTraits(.isHeader)
            TabView {
                selectionTab.tabItem { Text("Selection") }
                pathTab.tabItem { Text("Path") }
            }
            HStack {
                Button("Set Defaults") { settings.setDefaults() }
                Spacer()
                Text("Scale")
                ControlGroup {
                    Button("+") { settings.scale(by: 2) }
                        .help("Make all sizes twice as large")
                    Button("-") { settings.scale(by: 0.5) }
                        .help("Make all sizes half as large")
                }
                .fixedSize()
                Spacer()
                Button("Done", action: finish)
            }
        }
        .controlSize(.small)
        .font(.system(size: 11))
        .padding(14)
        .frame(width: 400, height: 305)
    }

    private var selectionTab: some View {
        VStack(alignment: .leading, spacing: 6) {
            title("Selection Rectangle")
            MarkRow(group: "Selection Rectangle", colorTitle: "Stroke Color", sizeTitle: "Stroke Width", mark: $settings.selectionStroke)
            title("Selection Handles")
            MarkRow(group: "Selection Handles", colorTitle: "Handle Color", sizeTitle: "Handle Size", mark: $settings.selectionHandle)
            Toggle("Checkerboard Background", isOn: $settings.showCheckerboardBackground)
                .padding(.top, 14)
            Toggle("Validate Element Placement with SVG DTD Rules", isOn: $settings.validateElementPlacement)
        }
        .tabContent()
    }

    private var pathTab: some View {
        VStack(alignment: .leading, spacing: 3) {
            title("Path Endpoint Markers")
            MarkRow(group: "Path Endpoint Markers", colorTitle: "Stroke Color", sizeTitle: "Stroke Width", mark: $settings.pathEndpointStroke)
            MarkRow(group: "Path Endpoint Markers", colorTitle: "Fill Color", sizeTitle: "Fill Radius", mark: $settings.pathEndpointFill)
            title("Path Curve Point Markers")
                .padding(.top, 5)
            MarkRow(group: "Path Curve Point Markers", colorTitle: "Stroke Color", sizeTitle: "Stroke Width", mark: $settings.pathCurvePointStroke)
            MarkRow(group: "Path Curve Point Markers", colorTitle: "Fill Color", sizeTitle: "Fill Radius", mark: $settings.pathCurvePointFill)
            title("Path Curve Angle Lines")
                .padding(.top, 5)
            MarkRow(group: "Path Curve Angle Lines", colorTitle: "Stroke Color", sizeTitle: "Stroke Width", mark: $settings.pathLineStroke)
        }
        .tabContent()
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .bold()
            .accessibilityAddTraits(.isHeader)
    }
}

private extension View {
    func tabContent() -> some View {
        padding(.horizontal, 18)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The color and the size of one kind of mark
private struct MarkRow: View {
    let group: String
    let colorTitle: String
    let sizeTitle: String
    @Binding var mark: ToolSettings.Mark

    var body: some View {
        HStack(spacing: 6) {
            ColorPicker("", selection: color, supportsOpacity: false)
                .labelsHidden()
                .accessibilityLabel("\(group), \(colorTitle)")
            Text(colorTitle)
                .frame(width: 100, alignment: .leading)
                .accessibilityHidden(true)
            TextField("", text: $mark.size)
                .multilineTextAlignment(.trailing)
                .frame(width: 52)
                .accessibilityLabel("\(group), \(sizeTitle)")
            Stepper("", onIncrement: { step(by: 1) }, onDecrement: { step(by: -1) })
                .labelsHidden()
                .accessibilityLabel("\(group), \(sizeTitle)")
            Text(sizeTitle)
                .accessibilityHidden(true)
        }
    }

    private var color: Binding<Color> {
        Binding { Color(nsColor: mark.color) } set: { mark.color = NSColor($0) }
    }

    private func step(by amount: Float) {
        let limits: ClosedRange<Float> = 0...1000
        let number = ToolSettings.number(in: mark.size).clamped(to: limits)
        mark.size = ToolSettings.text(for: (number + amount).clamped(to: limits))
    }
}

private extension Float {
    func clamped(to limits: ClosedRange<Float>) -> Float {
        Swift.min(Swift.max(self, limits.lowerBound), limits.upperBound)
    }
}
