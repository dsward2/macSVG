//
//  ValidAttributesList.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import Observation
import SwiftUI

/// The list of attributes that the SVG DTD allows for the selected element.
///
/// ValidAttributesController fills it. The Add button of the attributes table adds the selected attribute, and
/// the Help button shows its documentation.
@MainActor
@Observable
@objc(MacSVGValidAttributesList)
final class ValidAttributesList: NSObject {
    fileprivate struct Row: Identifiable {
        let name: String
        let defaultValue: String
        let values: String
        var id: String { name }
    }

    fileprivate private(set) var rows: [Row] = []
    @objc fileprivate(set) var selectedAttributeName: String?
    /// Whether the list has the keyboard focus
    @ObservationIgnored @objc fileprivate(set) var isFocused = false

    /// Takes the attributes of an element as SVGDTDData has them, by name, and selects none.
    @objc func setAttributes(_ attributes: [String: [String: Any]]) {
        rows = attributes.keys.sorted().map { name in
            // #IMPLIED and #REQUIRED are not values, and #FIXED comes before one
            let defaults = (attributes[name]?["default_value"] as? [String] ?? []).filter { !$0.hasPrefix("#") }
            let types = attributes[name]?["attribute_type"] as? [String] ?? []
            return Row(name: name, defaultValue: defaults.joined(separator: ", "),
                       values: types == ["CDATA"] ? "" : types.joined(separator: ", "))
        }
        selectedAttributeName = nil
    }

    func makeView() -> NSView {
        FillingHostingView(rootView: ValidAttributesTable(list: self))
    }
}

private struct ValidAttributesTable: View {
    @Bindable var list: ValidAttributesList
    @FocusState private var isFocused: Bool

    var body: some View {
        // At the least width of the pane the columns fit without scrolling. The values get what is left of a wider one.
        Table(list.rows, selection: $list.selectedAttributeName) {
            TableColumn("Attribute") { ValidAttributeText($0.name) }
                .width(min: 40, ideal: 130, max: 170)
            TableColumn("Default") { ValidAttributeText($0.defaultValue) }
                .width(min: 10, ideal: 42, max: 100)
            TableColumn("Values") { ValidAttributeText($0.values) }
                .width(min: 10, ideal: 30)
        }
        .alternatingRowBackgrounds(.disabled)
        .environment(\.defaultMinListRowHeight, 16)
        .focused($isFocused)
        .onChange(of: isFocused) { list.isFocused = isFocused }
    }
}

private struct ValidAttributeText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .lineLimit(1)
            .padding(.vertical, -3)      // rows as close together as in a small list
            .help(text)
    }
}
