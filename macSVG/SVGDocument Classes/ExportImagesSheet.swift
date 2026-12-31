//
//  ExportImagesSheet.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import Observation
import SwiftUI

/// What the user chose in the Export Images sheet. Numbers stay as typed; the window controller reads them.
@MainActor
@Observable
@objc(MacSVGExportImagesSettings)
final class ExportImagesSettings: NSObject {
    enum Output: String, CaseIterable {
        case currentImage = "Current Image Only"
        case animation = "Animation Images"
    }

    enum Format: String, CaseIterable {
        case png = "PNG", jpeg = "JPEG", tiff = "TIFF"
    }

    var output = Output.currentImage
    var format = Format.png

    @objc var width = ""
    @objc var height = ""
    /// Editing the width or height also changes the other one.
    @objc var isProportional = true { didSet { rememberProportion() } }
    /// The width and height that give the proportion. They stay the same while a size is typed.
    @ObservationIgnored private var proportion: (width: Double, height: Double)?
    @objc var startTime = "0.0"
    @objc var endTime = ""
    @objc var framesPerSecond = ""
    /// Says where the proposed end time comes from.
    @objc var endTimeNote: String?

    @objc var outputTitle: String { output.rawValue }
    @objc var formatTitle: String { format.rawValue }
    @objc var isAnimation: Bool { output == .animation }
    /// JPEG has no alpha channel. The other formats always include it.
    @objc var includesAlpha: Bool { format != .jpeg }

    /// Call this when the size is set, not typed.
    func rememberProportion() {
        guard let width = Double(width), let height = Double(height), width > 0, height > 0 else {
            proportion = nil
            return
        }
        proportion = (width, height)
    }

    func typeWidth(_ text: String) {
        guard text != width else { return }
        width = text
        guard isProportional, let proportion, let value = Double(text), value > 0 else { return }
        height = Self.pixels(value * proportion.height / proportion.width)
    }

    func typeHeight(_ text: String) {
        guard text != height else { return }
        height = text
        guard isProportional, let proportion, let value = Double(text), value > 0 else { return }
        width = Self.pixels(value * proportion.width / proportion.height)
    }

    private static func pixels(_ value: Double) -> String {
        String(format: "%.0f", max(1, value.rounded()))
    }
}

/// What the progress sheet shows. The converter sets it for each frame.
@MainActor
@Observable
@objc(MacSVGExportImagesProgress)
final class ExportImagesProgress: NSObject {
    @objc var path = ""
    @objc var currentTime = ""
}

/// The two sheets of one image export. Use a new object for each export.
@MainActor
@objc(MacSVGExportImagesSheet)
final class ExportImagesSheet: NSObject {
    @objc let settings = ExportImagesSettings()
    @objc let progress = ExportImagesProgress()

    private var openSheet: NSWindow?

    /// Shows the settings. The completion handler gets true for OK.
    @objc func beginSettings(for window: NSWindow, completionHandler: @escaping (Bool) -> Void) {
        begin(ExportImagesSettingsView(settings: settings) { [weak self] accepted in
            self?.end(accepted ? .OK : .cancel)
        }, for: window) { completionHandler($0 == .OK) }
    }

    /// Shows the progress until `endProgress` or the Cancel button.
    @objc func beginProgress(for window: NSWindow, cancelHandler: @escaping () -> Void) {
        begin(ExportImagesProgressView(settings: settings, progress: progress) { [weak self] in
            self?.end(.cancel)
        }, for: window) { if $0 == .cancel { cancelHandler() } }
    }

    @objc func endProgress() {
        end(.stop)
    }

    private func begin(_ view: some View, for window: NSWindow, completionHandler: @escaping (NSApplication.ModalResponse) -> Void) {
        let sheet = NSWindow(contentViewController: NSHostingController(rootView: view))
        sheet.isReleasedWhenClosed = false
        sheet.isRestorable = false
        openSheet = sheet
        window.beginSheet(sheet, completionHandler: completionHandler)
    }

    private func end(_ response: NSApplication.ModalResponse) {
        guard let sheet = openSheet else { return }
        openSheet = nil
        sheet.sheetParent?.endSheet(sheet, returnCode: response)
        sheet.orderOut(nil)
    }
}

private struct ExportImagesSettingsView: View {
    @Bindable var settings: ExportImagesSettings
    let finish: (Bool) -> Void

    @FocusState private var widthIsFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Export Images")
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Picker("Output Options:", selection: $settings.output) {
                ForEach(ExportImagesSettings.Output.allCases, id: \.self) { Text($0.rawValue) }
            }
            .fixedSize()
            HStack(spacing: 14) {
                Picker("Image Output Format:", selection: $settings.format) {
                    ForEach(ExportImagesSettings.Format.allCases, id: \.self) { Text($0.rawValue) }
                }
                .fixedSize()
                if settings.includesAlpha {
                    Toggle("Include Alpha Channel", isOn: .constant(true))
                        .disabled(true)
                }
            }
            HStack(spacing: 14) {
                sizeFields
                Toggle("Proportional Width/Height", isOn: $settings.isProportional)
            }
            // Keeps its space, so that the sheet does not change its size
            VStack(alignment: .leading, spacing: 6) {
                if settings.isAnimation {
                    HStack(spacing: 14) {
                        field("Start Time:", text: $settings.startTime)
                        field("End Time:", text: $settings.endTime)
                            .help(settings.endTimeNote ?? "")
                        field("Frames Per Second:", text: $settings.framesPerSecond)
                    }
                    if let note = settings.endTimeNote {
                        Text(note)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
            HStack {
                Spacer()
                Button { finish(false) } label: { Text("Cancel").frame(minWidth: 50) }
                    .keyboardShortcut(.cancelAction)
                Button { finish(true) } label: { Text("OK").frame(minWidth: 50) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear {
            settings.rememberProportion()
            widthIsFocused = true
        }
    }

    private var sizeFields: some View {
        HStack(spacing: 3) {
            VStack(alignment: .trailing, spacing: 6) {
                field("Width:", text: Binding { settings.width } set: { settings.typeWidth($0) })
                    .focused($widthIsFocused)
                field("Height:", text: Binding { settings.height } set: { settings.typeHeight($0) })
            }
            // Keeps its space, so that nothing moves
            ProportionalLink(names: "Width and Height")
                .opacity(settings.isProportional ? 1 : 0)
                .accessibilityHidden(!settings.isProportional)
        }
        .fixedSize()
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .fixedSize()
                .accessibilityHidden(true)
            TextField("", text: text)
                .accessibilityLabel(title)
                .frame(width: 57)
        }
    }
}

/// A bracket with a link symbol beside two fields that change together, like ProportionalLinkView in the plug-ins.
private struct ProportionalLink: View {
    let names: String

    var body: some View {
        HStack(spacing: 2) {
            BracketShape()
                .stroke(.secondary, lineWidth: 1)
                .frame(width: 5, height: 28)
            Image(systemName: "link")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .help("\(names) change together")
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("\(names) change together")
    }

    private struct BracketShape: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY + 0.5))
                path.addLine(to: CGPoint(x: rect.maxX - 0.5, y: rect.minY + 0.5))
                path.addLine(to: CGPoint(x: rect.maxX - 0.5, y: rect.maxY - 0.5))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - 0.5))
            }
        }
    }
}

private struct ExportImagesProgressView: View {
    let settings: ExportImagesSettings
    let progress: ExportImagesProgress
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Exporting images…")
                .accessibilityAddTraits(.isHeader)
            Text(progress.path)
                .lineLimit(6)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, minHeight: 99, maxHeight: 99, alignment: .topLeading)
            row("Output Image Format:", settings.formatTitle)
            row("Output Options:", settings.outputTitle)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    row("Width:", settings.width)
                    row("Height:", settings.height)
                    row("Frames Per Second:", settings.framesPerSecond)
                    row("Include Alpha Channel:", settings.includesAlpha ? "Yes" : "No")
                }
                Spacer()
                VStack(alignment: .leading, spacing: 8) {
                    row("Start Time:", settings.startTime)
                    row("End Time:", settings.endTime)
                    row("Current Time:", progress.currentTime)
                        .monospacedDigit()
                }
                .frame(width: 170, alignment: .leading)
            }
            HStack {
                Spacer()
                Button { cancel() } label: { Text("Cancel").frame(minWidth: 50) }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 417)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Text(value)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
