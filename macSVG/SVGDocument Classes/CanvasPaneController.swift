//
//  CanvasPaneController.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// The pane of a document window with the drawing, its two rulers, and the checkered background behind it.
///
/// It only loads the views, from CanvasPane.xib. The window controller connects them to the objects
/// that use them, in `setUpCanvasPane`.
@objc(MacSVGCanvasPaneController)
final class CanvasPaneController: NSViewController {
    /// A CheckeredBackgroundView
    @IBOutlet private(set) var checkeredBackground: NSView!
    /// An SVGWebView
    @IBOutlet private(set) var webView: NSView!
    /// A HorizontalRulerView
    @IBOutlet private(set) var horizontalRuler: NSView!
    /// A VerticalRulerView
    @IBOutlet private(set) var verticalRuler: NSView!

    override var nibName: NSNib.Name? { "CanvasPane" }

    /// A missing connection would otherwise be a nil that Objective-C code ignores.
    override func viewDidLoad() {
        super.viewDidLoad()
        let outlets: [Any?] = [checkeredBackground, webView, horizontalRuler, verticalRuler]
        precondition(outlets.allSatisfy { $0 != nil }, "CanvasPane.xib has an outlet that is not connected")
    }
}
