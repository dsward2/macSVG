//
//  OthersDisplay.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import WebKit

/// Shows who else has a document open: circles in the title bar of its window, and outlines on the canvas around what
/// each person has selected, and where they point. All this is above the page, so it is never part of the drawing.
@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
final class OthersDisplay {
    private weak var webView: WebView?
    private weak var window: NSWindow?
    private let outlines = OutlinesView()
    private let bar: PeopleBar
    private var hidesLine: Timer?
    private var people: [SharedPerson] = []
    private var elements: [String: DOMElement] = [:]
    private var page: DOMDocument?

    init?(_ canvas: NSView, window: NSWindow, openChat: @escaping () -> Void) {
        guard let webView = canvas as? WebView, let pane = webView.superview else { return nil }
        self.webView = webView
        self.window = window
        bar = PeopleBar(openChat: openChat)
        outlines.frame = webView.frame
        outlines.autoresizingMask = webView.autoresizingMask
        pane.addSubview(outlines, positioned: .above, relativeTo: webView)

        window.addTitlebarAccessoryViewController(bar.accessory)
    }

    func remove() {
        hidesLine?.invalidate()
        outlines.removeFromSuperview()
        bar.accessory.removeFromParent()
    }

    func show(_ people: [SharedPerson], ownColor: Int) {
        bar.show(people, ownColor: ownColor)
        if people.map(\.activity.selection) != self.people.map(\.activity.selection) { elements = [:] }
        self.people = people
    }

    func showUnreadLines(_ count: Int) { bar.showUnreadLines(count) }

    /// Shows a line of the chat for some seconds, for someone who has the chat closed.
    func showLine(_ line: ChatLine?) {
        hidesLine?.invalidate()
        outlines.line = line
        guard line != nil else { return }
        let timer = Timer(timeInterval: 8, repeats: false) { [weak outlines] _ in MainActor.assumeIsolated { outlines?.line = nil } }
        RunLoop.main.add(timer, forMode: .common)
        hidesLine = timer
    }

    /// Where the page has something, in the coordinates of the drawing: call `update(pointers:)` first
    private var drawing: CGAffineTransform?

    /// The place in the drawing below the mouse pointer. Nil if the pointer is not on the canvas, or something is above it.
    var ownPointer: SharedPoint? {
        guard let window, let drawing, let content = webView?.mainFrame?.frameView?.documentView, window.isVisible else { return nil }
        let mouse = NSEvent.mouseLocation
        guard outlines.bounds.contains(outlines.convert(window.convertPoint(fromScreen: mouse), from: nil)),
              NSWindow.windowNumber(at: mouse, belowWindowWithWindowNumber: 0) == window.windowNumber else { return nil }
        let point = content.convert(window.convertPoint(fromScreen: mouse), from: nil), visible = content.visibleRect
        let place = CGPoint(x: point.x - visible.minX, y: point.y - visible.minY).applying(drawing.inverted())
        return place.x.isFinite && place.y.isFinite ? SharedPoint(x: place.x, y: place.y) : nil
    }

    /// The outlines follow animations, scrolling and the zoom, so call this about 20 times a second.
    func update(pointers: [String: SharedPoint]) {
        // A WebView that was closed, as when its window closes, has no frame anymore
        guard let webView, let frame = webView.mainFrame as WebFrame?, let page = frame.domDocument as DOMDocument?,
              let content = (frame.frameView as WebFrameView?)?.documentView else {
            outlines.outlines = []
            outlines.pointers = []
            drawing = nil
            return
        }
        if page !== self.page {
            self.page = page
            elements = [:]
        }
        let visible = content.visibleRect
        let scale = page.documentElement?.missingZoom(webView.value(forKey: "zoomFactor") as? CGFloat ?? 1) ?? 1
        drawing = page.documentElement?.macSVGClientTransform(scale: scale)
        outlines.pointers = people.compactMap { person in
            guard let drawing, let pointer = pointers[person.id] else { return nil }
            let place = CGPoint(x: pointer.x, y: pointer.y).applying(drawing)
            let point = outlines.convert(CGPoint(x: place.x + visible.minX, y: place.y + visible.minY), from: content)
            return OutlinesView.Pointer(point: point, color: person.color, name: person.name)
        }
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

    /// From the coordinates of the drawing to where the page shows them, for the root element
    func macSVGClientTransform(scale: CGFloat) -> CGAffineTransform? {
        var matrix = CGAffineTransform.identity
        guard (self as AnyObject).getMacSVGScreenCTM?(&matrix) ?? false else { return nil }
        let result = matrix.concatenating(CGAffineTransform(scaleX: scale, y: scale))
        return abs(result.a * result.d - result.b * result.c) > 1e-12 ? result : nil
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

    struct Pointer: Hashable {
        /// The tip of the arrow
        var point: NSPoint
        var color: Int
        var name: String
    }

    var outlines: [Outline] = [] {
        didSet { if outlines != oldValue { needsDisplay = true } }
    }
    var pointers: [Pointer] = [] {
        didSet { if pointers != oldValue { needsDisplay = true } }
    }
    /// Something that was just written in the chat
    var line: ChatLine? {
        didSet { if line != oldValue { needsDisplay = true } }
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
            drawLabel(label, color: outline.color) { _ in NSPoint(x: outline.rect.minX - 1, y: outline.rect.maxY + 1) }
        }
        for pointer in pointers where bounds.contains(pointer.point) { draw(pointer) }
        if let line {
            let text = line.text.split(whereSeparator: \.isNewline).joined(separator: " ")
            drawLabel("\(line.name): \(text)", color: line.color, size: 13, width: min(480, bounds.width - 24)) { _ in NSPoint(x: 12, y: 12) }
        }
    }

    private func draw(_ pointer: Pointer) {
        let arrow = NSBezierPath()
        arrow.move(to: pointer.point)
        for (x, y) in [(0.0, -17.0), (4.5, -12.8), (11.8, -12.3)] { arrow.line(to: NSPoint(x: pointer.point.x + x, y: pointer.point.y + y)) }
        arrow.close()
        arrow.lineJoinStyle = .round
        arrow.lineWidth = 3
        NSColor.white.setStroke()       // visible on any drawing
        arrow.stroke()
        PersonColor.color(pointer.color).setFill()
        arrow.fill()
        drawLabel(pointer.name, color: pointer.color) { NSPoint(x: pointer.point.x + 10, y: pointer.point.y - 16 - $0.height) }
    }

    private func drawLabel(_ label: String, color: Int, size: CGFloat = 11, width: CGFloat = 220, at origin: (NSSize) -> NSPoint) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: label, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: NSColor.white, .paragraphStyle: style
        ])
        var box = NSRect(origin: .zero, size: text.size()).insetBy(dx: -5, dy: -2)
        box.size.width = min(ceil(box.width), width)
        box.origin = origin(box.size)
        // Inside the canvas, also for an element that is only partly in it
        box.origin.x = max(0, min(box.minX, bounds.maxX - box.width))
        box.origin.y = max(0, min(box.minY, bounds.maxY - box.height))
        PersonColor.color(color).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        text.draw(in: box.insetBy(dx: 5, dy: 2))
    }
}
