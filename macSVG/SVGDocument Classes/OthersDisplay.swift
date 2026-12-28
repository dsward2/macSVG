//
//  OthersDisplay.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import WebKit

/// Shows who else has a document open: circles in the title bar of its window, and outlines on the canvas around what
/// each person has selected. The outlines are above the page, so they are never part of the drawing.
@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
final class OthersDisplay {
    private weak var webView: WebView?
    private let outlines = OutlinesView()
    private let bar = PeopleBar()
    private var people: [SharedPerson] = []
    private var elements: [String: DOMElement] = [:]
    private var page: DOMDocument?

    init?(_ canvas: NSView, window: NSWindow) {
        guard let webView = canvas as? WebView, let pane = webView.superview else { return nil }
        self.webView = webView
        outlines.frame = webView.frame
        outlines.autoresizingMask = webView.autoresizingMask
        pane.addSubview(outlines, positioned: .above, relativeTo: webView)

        window.addTitlebarAccessoryViewController(bar.accessory)
    }

    func remove() {
        outlines.removeFromSuperview()
        bar.accessory.removeFromParent()
    }

    func show(_ people: [SharedPerson], ownColor: Int) {
        bar.show(people, ownColor: ownColor)
        if people.map(\.activity.selection) != self.people.map(\.activity.selection) { elements = [:] }
        self.people = people
    }

    /// The outlines follow animations, scrolling and the zoom, so call this about 20 times a second.
    func update() {
        // A WebView that was closed, as when its window closes, has no frame anymore
        guard let webView, let frame = webView.mainFrame as WebFrame?, let page = frame.domDocument as DOMDocument?,
              let content = (frame.frameView as WebFrameView?)?.documentView else {
            outlines.outlines = []
            return
        }
        if page !== self.page {
            self.page = page
            elements = [:]
        }
        let visible = content.visibleRect
        let scale = page.documentElement?.missingZoom(webView.value(forKey: "zoomFactor") as? CGFloat ?? 1) ?? 1
        outlines.outlines = people.flatMap { person -> [OutlinesView.Outline] in
            let held = Set(person.activity.held)
            // Someone can change an element that is not selected
            let ids = person.activity.selection + person.activity.held.filter { !person.activity.selection.contains($0) }
            var outlines = ids.compactMap { id -> OutlinesView.Outline? in
                guard let box = element(id, in: page)?.macSVGClientRect(scale: scale) else { return nil }
                let rect = outlines.convert(box.offsetBy(dx: visible.minX, dy: visible.minY), from: content)
                return OutlinesView.Outline(rect: rect.insetBy(dx: -3, dy: -3), color: person.color, isHeld: held.contains(id))
            }
            if !outlines.isEmpty { outlines[0].label = person.name + (held.isEmpty ? "" : " – changing") }
            return outlines
        }
    }

    /// An element can be missing for a moment, until the page has it
    private func element(_ id: String, in page: DOMDocument) -> DOMElement? {
        if let element = elements[id], element.parent != nil { return element }
        let value = id.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        elements[id] = page.querySelector("[\(EditNode.identifierName)=\"\(value)\"]")
        return elements[id]
    }
}

/// From DOMElement+Measurements.h, which the bridging header leaves out because of WebView
@objc private protocol MeasuredElement {
    @objc(getMacSVGCTM:) func getMacSVGCTM(_ matrix: UnsafeMutablePointer<CGAffineTransform>) -> Bool
    @objc(getMacSVGScreenCTM:) func getMacSVGScreenCTM(_ matrix: UnsafeMutablePointer<CGAffineTransform>) -> Bool
    @objc(getMacSVGBBox:) func getMacSVGBBox(_ box: UnsafeMutablePointer<NSRect>) -> Bool
}

@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
private extension DOMElement {
    /// Where the page shows the element, with the zoom. Nil if it does not. getBoundingClientRect() leaves out the zoom.
    func macSVGClientRect(scale: CGFloat) -> NSRect? {
        var matrix = CGAffineTransform.identity, box = NSRect.zero
        let element = self as AnyObject
        guard element.getMacSVGBBox?(&box) ?? false, element.getMacSVGScreenCTM?(&matrix) ?? false, box.size != .zero else { return nil }
        return box.applying(matrix.concatenating(CGAffineTransform(scaleX: scale, y: scale)))
    }

    /// For the root element: what getScreenCTM() has to be multiplied with. It has the zoom on macOS 27, but not on
    /// macOS 14. getCTM() never has it.
    func missingZoom(_ zoom: CGFloat) -> CGFloat {
        var matrix = CGAffineTransform.identity, screen = CGAffineTransform.identity
        let element = self as AnyObject
        guard element.getMacSVGCTM?(&matrix) ?? false, element.getMacSVGScreenCTM?(&screen) ?? false, screen.a != 0 else { return 1 }
        return zoom * matrix.a / screen.a
    }
}

/// Above the canvas. Clicks go through it.
private final class OutlinesView: NSView {
    struct Outline: Hashable {
        var rect: NSRect
        var color: Int
        var isHeld: Bool
        var label: String?
    }

    var outlines: [Outline] = [] {
        didSet { if outlines != oldValue { needsDisplay = true } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
        setAccessibilityElement(false)      // the title bar has the same
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        for outline in outlines where outline.rect.intersects(bounds) {
            let path = NSBezierPath(rect: outline.rect)
            path.lineWidth = outline.isHeld ? 5 : 4
            NSColor.white.withAlphaComponent(0.8).setStroke()       // visible on any drawing
            path.stroke()
            path.lineWidth = outline.isHeld ? 3 : 2
            PersonColor.color(outline.color).setStroke()
            path.stroke()
        }
        for outline in outlines {
            guard let label = outline.label, outline.rect.intersects(bounds) else { continue }
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            let text = NSAttributedString(string: label, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white, .paragraphStyle: style
            ])
            var box = NSRect(origin: .zero, size: text.size()).insetBy(dx: -5, dy: -2)
            box.size.width = min(ceil(box.width), 220)
            box.origin = NSPoint(x: outline.rect.minX - 1, y: outline.rect.maxY + 1)
            // Inside the canvas, also for an element that is only partly in it
            box.origin.x = max(0, min(box.minX, bounds.maxX - box.width))
            box.origin.y = max(0, min(box.minY, bounds.maxY - box.height))
            PersonColor.color(outline.color).setFill()
            NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
            text.draw(in: box.insetBy(dx: 5, dy: 2))
        }
    }
}
