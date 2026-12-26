//
//  ToolSettings.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import Observation

/// How a document window shows the selection and the handles of the path editors. MacSVGDocumentObjects makes one for each window.
///
/// The canvas code reads the colors as "#rrggbb" and the sizes with "px".
@MainActor
@Observable
@objc(MacSVGToolSettings)
final class ToolSettings: NSObject, MacSVGToolSettingsReading {
    /// The color and the size of one kind of mark. The size stays as typed.
    struct Mark: Equatable {
        var color: NSColor
        var size: String
    }

    var selectionStroke = Mark(color: .blue, size: "1")
    var selectionHandle = Mark(color: .red, size: "7")
    var pathEndpointStroke = Mark(color: .blue, size: "1")
    var pathEndpointFill = Mark(color: .yellow, size: "3")
    var pathCurvePointStroke = Mark(color: .red, size: "1")
    var pathCurvePointFill = Mark(color: .yellow, size: "3")
    var pathLineStroke = Mark(color: .blue, size: "1")

    @objc var showCheckerboardBackground = true {
        didSet { checkeredBackgroundView?.needsDisplay = true }
    }
    /// Offers only the places that the SVG DTD allows when an element is moved or added.
    @objc var validateElementPlacement = true

    @ObservationIgnored private weak var checkeredBackgroundView: NSView?

    @objc(connectToPane:)
    func connect(to pane: CanvasPaneController) {
        checkeredBackgroundView = pane.checkeredBackground
    }

    func setDefaults() {
        let defaults = ToolSettings()
        for mark in Self.marks { self[keyPath: mark] = defaults[keyPath: mark] }
        showCheckerboardBackground = defaults.showCheckerboardBackground
        validateElementPlacement = defaults.validateElementPlacement
    }

    /// Multiplies all sizes.
    func scale(by factor: Float) {
        for mark in Self.marks {
            self[keyPath: mark].size = Self.text(for: Self.number(in: self[keyPath: mark].size) * factor)
        }
    }

    private static let marks: [ReferenceWritableKeyPath<ToolSettings, Mark>] = [
        \.selectionStroke, \.selectionHandle, \.pathEndpointStroke, \.pathEndpointFill,
        \.pathCurvePointStroke, \.pathCurvePointFill, \.pathLineStroke
    ]

    /// The number at the start of the text, or 0
    static func number(in text: String) -> Float {
        (text as NSString).floatValue
    }

    /// Up to six decimals, without zeros at the end. Always with a point, as SVG needs it.
    static func text(for number: Float) -> String {
        var text = String(format: "%f", number)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    // MARK: For the canvas code

    @objc var selectionStrokeColor: String { selectionStroke.hexColor }
    @objc var selectionStrokeWidth: String { selectionStroke.pixels }
    @objc var selectionHandleColor: String { selectionHandle.hexColor }
    @objc var selectionHandleSize: String { selectionHandle.pixels }

    @objc var pathEndpointStrokeColor: String { pathEndpointStroke.hexColor }
    @objc var pathEndpointStrokeWidth: String { pathEndpointStroke.pixels }
    @objc var pathEndpointFillColor: String { pathEndpointFill.hexColor }
    @objc var pathEndpointRadius: String { pathEndpointFill.pixels }

    @objc var pathCurvePointStrokeColor: String { pathCurvePointStroke.hexColor }
    @objc var pathCurvePointStrokeWidth: String { pathCurvePointStroke.pixels }
    @objc var pathCurvePointFillColor: String { pathCurvePointFill.hexColor }
    @objc var pathCurvePointRadius: String { pathCurvePointFill.pixels }

    @objc var pathLineStrokeColor: String { pathLineStroke.hexColor }
    @objc var pathLineStrokeWidth: String { pathLineStroke.pixels }
}

private extension ToolSettings.Mark {
    var pixels: String { size + "px" }

    var hexColor: String {
        guard let color = color.usingColorSpace(.genericRGB) else { return "#000000" }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent]
        return "#" + parts.map { String(format: "%02x", Int(min(max($0, 0), 1) * 255.9999)) }.joined()
    }
}
