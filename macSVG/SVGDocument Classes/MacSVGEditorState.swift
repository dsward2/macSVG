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
/// Nothing uses this class yet. The window controller, the web view and the selection manager
/// still own these values, and will be changed to keep them here.
@MainActor
@Observable
@objc(MacSVGEditorState)
final class MacSVGEditorState: NSObject {
    /// One of the `toolMode...` constants in `MacSVGToolModes.h`.
    @objc var toolMode = UInt(toolModeArrowCursor)

    /// The kind of segment the path tool adds: a title in the path editor's pop-up menu.
    @objc var pathMode = "Cubic Curve"

    /// The `macsvgid` of each selected element, in the order they were selected. Holds no element
    /// objects, because Undo replaces those.
    @objc var selectedElementIDs: [String] = []

    /// The scale of the canvas. 1 is actual size.
    @objc var zoomFactor: Float = 1

    /// Whether the canvas shows animations: the Animate checkbox, which is off in a new window.
    @objc var animationEnabled = false

    /// Whether the animation clock is stopped. It runs in a new window, even with `animationEnabled` off.
    @objc var animationPaused = false
}
