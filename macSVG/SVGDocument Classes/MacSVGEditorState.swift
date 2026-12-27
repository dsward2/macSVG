//
//  MacSVGEditorState.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation
import Observation

/// The editing state of one document window, for Objective-C and SwiftUI.
///
/// A SwiftUI view that reads a property here is updated when Objective-C or Swift code sets it.
/// Use it on the main thread only.
///
/// The window controller creates one. The tool mode, path mode, zoom and `animationEnabled` are kept
/// only here: the older `currentToolMode`, `selectedPathMode` and `zoomFactor` properties and the
/// window controller's `animationEnabled` read and set them.
///
/// Read the selection and `animationPaused` here, but do not set them. The selection manager and the
/// web view keep them up to date.
@MainActor
@Observable
@objc(MacSVGEditorState)
final class MacSVGEditorState: NSObject {
    /// One of the `toolMode...` constants in `MacSVGToolModes.h`.
    @objc var toolMode = UInt(toolModeArrowCursor)

    /// Whether the palette shows the Transform tool as chosen. Then `toolMode` is `toolModePlugin`.
    @objc var transformToolActive = false

    /// What the Transform tool does: 1 to 5 for translate, scale, rotate, skewX and skewY.
    @objc var transformToolMode = 1

    /// Whether the person can only look at the document: a shared one whose owner allows no changes.
    /// Set it with the document's `isViewOnly`, which also ends what is being edited.
    @objc var isViewOnly = false

    /// Whether the panel above the outline shows the list of SVG elements instead of the tools
    @objc var elementsPanelShown = false

    /// Whether a row is selected in the outline. That can also be a comment or a text, which has no `macsvgid`.
    @objc var outlineHasSelection = false

    /// Whether the Help button of the attributes table is on
    @objc var attributeHelpEnabled = true

    /// The kind of segment the path tool adds: a title in the path editor's pop-up menu.
    @objc var pathMode = "Cubic Curve"

    /// The `macsvgid` of each selected element, in the order they were selected. Holds no element
    /// objects, because Undo replaces those. To change the selection, use the selection manager.
    @objc var selectedElementIDs: [String] = []

    /// For the selection manager. Setting the whole array for each element would be slow in Select All.
    @objc func addSelectedElementID(_ elementID: String) {
        selectedElementIDs.append(elementID)
    }

    /// The scale of the canvas. 1 is actual size.
    @objc var zoomFactor: Float = 1

    /// Whether the canvas shows animations: the Animate checkbox, which is off in a new window.
    /// Set it with the window controller's `animationEnabled`, which also sets the checkbox.
    @objc var animationEnabled = false

    /// Whether the animation clock is stopped. It runs in a new window, even with `animationEnabled` off.
    /// Follows the web page, because a script in the drawing can also stop the clock.
    /// It is also true for a moment after the page loads, until its clock starts.
    @objc var animationPaused = false
}
