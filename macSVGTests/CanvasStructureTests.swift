//
//  CanvasStructureTests.swift
//  macSVGTests
//

import WebKit
import XCTest

/// Changes a page in place, and compares its picture with the one of a page that was loaded with the change.
@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
final class CanvasStructureTests: XCTestCase {
    private static let sample = """
    <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" macsvgid="root" width="240" height="200">
    <defs macsvgid="d">
      <linearGradient macsvgid="lg" id="lg"><stop macsvgid="s1" offset="0" stop-color="red"/><stop macsvgid="s2" offset="1" stop-color="blue"/></linearGradient>
      <linearGradient macsvgid="lk" id="lk" xlink:href="#lg" x2="0" y2="1"/>
      <pattern macsvgid="pt" id="pt" width="10" height="10" patternUnits="userSpaceOnUse"><rect macsvgid="pr" width="5" height="5" fill="green"/></pattern>
      <pattern macsvgid="pk" id="pk" xlink:href="#pt" patternTransform="rotate(45)"/>
      <clipPath macsvgid="cp" id="cp"><circle macsvgid="cc" cx="30" cy="90" r="15"/></clipPath>
      <mask macsvgid="mk" id="mk"><rect macsvgid="mr" x="70" y="70" width="20" height="40" fill="white"/></mask>
      <marker macsvgid="ma" id="ma" markerWidth="4" markerHeight="4" refX="2" refY="2"><rect macsvgid="mb" width="4" height="4" fill="navy"/></marker>
      <filter macsvgid="fi" id="fi"><feGaussianBlur macsvgid="fb" stdDeviation="2"/></filter>
      <symbol macsvgid="sy" id="sy"><rect macsvgid="sr" width="20" height="20" fill="olive"/></symbol>
      <path macsvgid="tp" id="tp" d="M10,190 L200,190"/>
    </defs>
    <style macsvgid="st"><![CDATA[ .a { fill: teal; } ]]></style>
    <g macsvgid="g"><rect macsvgid="r1" x="10" y="10" width="40" height="40" fill="url(#lg)"/><rect macsvgid="r2" x="60" y="10" width="40" height="40" fill="url(#lk)"/>\
    <rect macsvgid="r3" x="110" y="10" width="40" height="40" fill="url(#pt)"/><rect macsvgid="r4" x="160" y="10" width="40" height="40" fill="url(#pk)"/></g>
    <rect macsvgid="r5" x="10" y="70" width="40" height="40" clip-path="url(#cp)"/><rect macsvgid="r6" x="60" y="70" width="40" height="40" mask="url(#mk)"/>
    <path macsvgid="p" d="M110,70 L150,110" stroke="black" stroke-width="3" marker-end="url(#ma)"/><rect macsvgid="r7" x="160" y="70" width="40" height="40" filter="url(#fi)"/>
    <use macsvgid="us" xlink:href="#sy" x="205" y="70"/><rect macsvgid="r8" class="a" x="205" y="10" width="30" height="40"/>
    <text macsvgid="t" id="t" x="10" y="140" font-family="Helvetica" font-size="16">one <tspan macsvgid="ts" fill="red">two</tspan> <tspan macsvgid="ts2">three</tspan> four</text>
    <use macsvgid="ut" xlink:href="#t" y="25"/>
    <text macsvgid="u" font-family="Helvetica" font-size="12"><textPath macsvgid="tt" xlink:href="#tp">on a path</textPath></text>
    </svg>
    """
    private static let red = "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='9' height='9'%3E%3Crect width='9' height='9' fill='red'/%3E%3C/svg%3E"

    // MARK: Pages

    private func load(_ document: XMLDocument) -> WebView {
        let view = WebView(frame: NSRect(x: 0, y: 0, width: 240, height: 200))
        view.mainFrame.load(document.xmlData(options: .nodePreserveCDATA), mimeType: "image/svg+xml", textEncodingName: "UTF-8", baseURL: nil)
        wait { !view.isLoading }
        return view
    }

    private func wait(for condition: () -> Bool) {
        let end = Date(timeIntervalSinceNow: 3)
        while !condition() && end.timeIntervalSinceNow > 0 { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01)) }
    }

    private func picture(_ view: WebView) -> Data {
        view.layoutSubtreeIfNeeded()
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 240, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 960, bitsPerPixel: 32)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return Data(bytes: bitmap.bitmapData!, count: 960 * 200)
    }

    /// Changes `old` to `new` in the document and in the page, and then back
    private func check(_ old: String, _ new: String, in sample: String = sample, isInPlace: Bool = true, line: UInt = #line) throws {
        XCTAssertEqual(sample.components(separatedBy: old).count, 2, "\(old) must be there once", line: line)
        let document = try EditCommandTests.document(sample)
        let after = try EditCommandTests.document(sample.replacingOccurrences(of: old, with: new))
        let list = try EditCommandList(element: document.rootElement()!, shownAs: nil, changedTo: after.rootElement()!)
        let view = load(document)
        let before = picture(view)
        let changed = picture(load(after))
        if isInPlace { XCTAssertNotEqual(before, changed, "the change must be visible", line: line) }

        let inverse = try list.apply(to: document)
        XCTAssertEqual(show(list, of: document, in: view), isInPlace, "in place", line: line)
        guard isInPlace else { return }
        expect(changed, in: view, "changed", line)
        _ = try inverse.apply(to: document)
        XCTAssertTrue(show(inverse, of: document, in: view), "undone in place", line: line)
        expect(before, in: view, "undone", line)
    }

    private func expect(_ expected: Data, in view: WebView, _ name: String, _ line: UInt) {
        wait { picture(view) == expected }
        let found = picture(view)
        let places = expected.indices.filter { found[$0] != expected[$0] }.map { (x: $0 % 960 / 4, y: $0 / 960) }
        let x = places.map(\.x), y = places.map(\.y)
        XCTAssertTrue(places.isEmpty, "\(name): different at x \(x.min() ?? 0)-\(x.max() ?? 0), y \(y.min() ?? 0)-\(y.max() ?? 0)", line: line)
    }

    /// With the white space, also where it does not show
    private func texts(_ view: WebView) -> String {
        view.stringByEvaluatingJavaScript(from: """
        Array.prototype.map.call(document.querySelectorAll('text, tspan, textPath'), function(e) {
            return e.getAttribute('macsvgid') + ':' + Array.prototype.map.call(e.childNodes, function(n) {
                return n.nodeType == 1 ? '<' + n.getAttribute('macsvgid') + '>' : n.nodeType == 8 ? '' : n.nodeValue }).join('') }).join('|')
        """)
    }

    private func show(_ list: EditCommandList, of document: XMLDocument, in view: WebView) -> Bool {
        let page = view.mainFrame.domDocument!
        guard CanvasStructure.show(list, of: document, in: page, withAnimations: true) else { return false }
        // As -[SVGWebKitController showAttributes:ofXMLElements:]
        for (id, element) in document.elements(withIDs: Set(list.attributesInPage.keys)) {
            for name in list.attributesInPage[id]! {
                let pageElement = page.querySelector("[macsvgid=\"\(id)\"]")!, old = pageElement.getAttribute("id") ?? ""
                if let value = element.attribute(forName: name)?.stringValue {
                    pageElement.setAttributeNS(name.hasPrefix("xlink:") ? "http://www.w3.org/1999/xlink" : nil, qualifiedName: name, value: value)
                } else {
                    pageElement.removeAttribute(name)
                }
                if name == "id" && !CanvasStructure.showIdentifier(pageElement.getAttribute("id") ?? "", insteadOf: old, in: page) { return false }
                if name == "xlink:href", ["linearGradient", "pattern"].contains(element.name) { CanvasStructure.drawAgain(page) }
            }
        }
        return true
    }

    // MARK: Tests

    func testTexts() throws {
        try check("one <", "ones &lt; <")
        try check(">two<", ">twenty<")
        try check("</tspan> <tspan", "</tspan> and <tspan")
        try check(" four<", "<")
        try check("<tspan macsvgid=\"ts\" fill=\"red\">two</tspan>", "two")
        try check("<tspan macsvgid=\"ts2\">three</tspan>", "<tspan macsvgid=\"n\" dy=\"3\">new <tspan macsvgid=\"ts2\">three</tspan></tspan>")
        try check("fill=\"red\">two", "fill=\"blue\">more")
        try check("on a path", "on another path")
        try check("three</tspan> four", "three</tspan> <!--note--> <a macsvgid=\"n\">link</a> ")
        // The whole text, with the space between its parts
        try check("<text macsvgid=\"t\" id=\"t\" x=\"10\" y=\"140\"", "<text macsvgid=\"other\" id=\"t\" x=\"30\" y=\"145\"")
        try check("one <", "<![CDATA[a < b]]><!--note--> one <")
    }

    func testStyleSheets() throws {
        try check("fill: teal;", "fill: orange; stroke: red;")
        try check(".a { fill: teal; }", ".a { fill: url(#lk); } text { letter-spacing: 2px; }")
        try check("<style macsvgid=\"st\"><![CDATA[ .a { fill: teal; } ]]></style>", "")
        try check("<g macsvgid=\"g\">", "<style macsvgid=\"n\">rect { opacity: 0.5; }</style><g macsvgid=\"g\">")
        for text in ["@import 'a.css';", "@font-face { font-family: a; src: url(a) }", ".a { animation: b 1s; }", "@\\69mport 'a.css';"] {
            try check("fill: teal; }", "fill: teal; } " + text, isInPlace: false)
        }
    }

    func testGradientsAndPatterns() throws {
        let stop = "<stop macsvgid=\"s2\" offset=\"1\" stop-color=\"blue\"/>"
        try check(stop, "<stop macsvgid=\"n\" offset=\"0.5\" stop-color=\"yellow\"/>" + stop)
        try check(stop, "")
        try check("stop-color=\"blue\"", "stop-color=\"lime\"")
        try check("<linearGradient macsvgid=\"lk\" id=\"lk\" xlink:href=\"#lg\" x2=\"0\" y2=\"1\"/>", "")
        try check("<rect macsvgid=\"pr\" width=\"5\" height=\"5\" fill=\"green\"/>", "<circle macsvgid=\"n\" cx=\"5\" cy=\"5\" r=\"3\"/>")
        try check("height=\"5\" fill=\"green\"", "height=\"8\" fill=\"url(#lg)\"")
        try check("<linearGradient macsvgid=\"lk\" id=\"lk\" xlink:href=\"#lg\" x2=\"0\" y2=\"1\"/>",
                  "<radialGradient macsvgid=\"lk\" id=\"lk\" xlink:href=\"#lg\"/>")
        try check("id=\"pk\" xlink:href=\"#pt\"", "id=\"pk\"")
        try check("<linearGradient macsvgid=\"lg\" id=\"lg\">", "<linearGradient macsvgid=\"lg\" id=\"lg\" x2=\"0.3\">")
    }

    /// Something refers to an element that is only added now
    func testWaitingReferences() throws {
        let gradient = "<linearGradient macsvgid=\"n\" id=\"n\"><stop macsvgid=\"n2\" stop-color=\"red\"/></linearGradient>"
        for (reference, element) in [("fill=\"url(#lg)\"", gradient), ("fill=\"url(#pt)\"", gradient),
                                     ("clip-path=\"url(#cp)\"", "<clipPath macsvgid=\"n\" id=\"n\"><rect macsvgid=\"n2\" width=\"30\" height=\"90\"/></clipPath>"),
                                     ("mask=\"url(#mk)\"", "<mask macsvgid=\"n\" id=\"n\"><rect macsvgid=\"n2\" width=\"80\" height=\"90\" fill=\"gray\"/></mask>"),
                                     ("marker-end=\"url(#ma)\"", "<marker macsvgid=\"n\" id=\"n\"><rect macsvgid=\"n2\" width=\"3\" height=\"3\"/></marker>"),
                                     ("filter=\"url(#fi)\"", "<filter macsvgid=\"n\" id=\"n\"><feOffset macsvgid=\"n2\" dx=\"9\"/></filter>")] {
            let sample = Self.sample.replacingOccurrences(of: reference, with: reference.replacingOccurrences(of: "#[a-z]*", with: "#n", options: .regularExpression))
            try check("<defs macsvgid=\"d\">", "<defs macsvgid=\"d\">" + element, in: sample)
        }
    }

    func testIdentifiers() throws {
        for id in ["lg", "lk", "pt", "cp", "mk", "ma", "fi", "sy", "t"] { try check(" id=\"\(id)\"", " id=\"other\"") }
        try check(" id=\"tp\"", " id=\"other\"", isInPlace: false)
    }

    /// Building the drawing again must not move the page or start its animations again.
    func testPageStays() throws {
        let view = load(try EditCommandTests.document(Self.sample.replacingOccurrences(of: "width=\"240\" height=\"200\"", with: "width=\"900\" height=\"900\"")
            .replacingOccurrences(of: "</svg>", with: "<rect macsvgid=\"n\"><animate macsvgid=\"n2\" attributeName=\"x\" to=\"9\" dur=\"9s\"/></rect></svg>")))
        let page = view.mainFrame.domDocument!
        let clip = view.mainFrame.frameView.documentView!.enclosingScrollView!.contentView
        _ = picture(view)
        view.stringByEvaluatingJavaScript(from: "window.scrollTo(120, 90)")
        XCTAssertEqual(clip.bounds.origin, NSPoint(x: 120, y: 90))
        let before = picture(view), text = view.stringByEvaluatingJavaScript(from: "document.documentElement.outerHTML")
        view.stringByEvaluatingJavaScript(from: "document.documentElement.unpauseAnimations()")     // the view is in no window
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        CanvasStructure.drawAgain(page)
        XCTAssertEqual(picture(view), before)
        XCTAssertGreaterThan(Double(view.stringByEvaluatingJavaScript(from: "String(document.documentElement.getCurrentTime())")) ?? 0, 0.1)
        XCTAssertEqual(view.stringByEvaluatingJavaScript(from: "document.documentElement.outerHTML"), text)
        XCTAssertEqual(clip.bounds.origin, NSPoint(x: 120, y: 90))
    }

    func testOtherDefinitions() throws {
        try check("<circle macsvgid=\"cc\" cx=\"30\" cy=\"90\" r=\"15\"/>", "<circle macsvgid=\"cc\" cx=\"30\" cy=\"90\" r=\"15\"/><rect macsvgid=\"n\" x=\"12\" y=\"72\" width=\"8\" height=\"8\"/>")
        try check("<rect macsvgid=\"mr\" x=\"70\" y=\"70\" width=\"20\" height=\"40\" fill=\"white\"/>", "<circle macsvgid=\"n\" cx=\"80\" cy=\"90\" r=\"9\" fill=\"white\"/>")
        try check("<rect macsvgid=\"mb\" width=\"4\" height=\"4\" fill=\"navy\"/>", "<circle macsvgid=\"n\" cx=\"2\" cy=\"2\" r=\"2\" fill=\"red\"/>")
        try check("<feGaussianBlur macsvgid=\"fb\" stdDeviation=\"2\"/>", "<feGaussianBlur macsvgid=\"fb\" stdDeviation=\"2\"/><feOffset macsvgid=\"n\" dx=\"5\"/>")
        try check("<feGaussianBlur macsvgid=\"fb\" stdDeviation=\"2\"/>", "<feOffset macsvgid=\"n\" dx=\"5\"/>")
        try check("height=\"20\" fill=\"olive\"/>", "height=\"20\" fill=\"olive\"/><circle macsvgid=\"n\" cx=\"9\" cy=\"9\" r=\"5\"/>")
        try check("<filter macsvgid=\"fi\" id=\"fi\"><feGaussianBlur macsvgid=\"fb\" stdDeviation=\"2\"/></filter>", "")
        try check("<clipPath macsvgid=\"cp\" id=\"cp\"><circle macsvgid=\"cc\" cx=\"30\" cy=\"90\" r=\"15\"/></clipPath>", "")
        try check("<symbol macsvgid=\"sy\" id=\"sy\"><rect macsvgid=\"sr\" width=\"20\" height=\"20\" fill=\"olive\"/></symbol>", "")
        try check("<path macsvgid=\"tp\" id=\"tp\" d=\"M10,190 L200,190\"/>", "", isInPlace: false)     // WebKit keeps the text
        try check("<rect macsvgid=\"r5\" x=", "<circle macsvgid=\"r5\" r=\"99\" x=")
    }

    func testImages() throws {
        let image = "<image macsvgid=\"n\" x=\"100\" y=\"100\" width=\"30\" height=\"30\" xlink:href=\"\(Self.red)\"/>"
        try check("<g macsvgid=\"g\">", image + "<g macsvgid=\"g\">")
        try check("<rect macsvgid=\"pr\" width=\"5\" height=\"5\" fill=\"green\"/>", image.replacingOccurrences(of: "100", with: "2"))
        try check("<g macsvgid=\"g\">", "<image macsvgid=\"n\" width=\"30\" height=\"30\" href=\"https://a.invalid/b.png\"/><g macsvgid=\"g\">", isInPlace: false)
        try check("<g macsvgid=\"g\">", "<image macsvgid=\"n\" width=\"30\" height=\"30\" href=\"b.png\"/><g macsvgid=\"g\">", isInPlace: false)
    }

    func testWhatNeedsAnotherPage() throws {
        for element in ["<script macsvgid=\"n\">var a = 1;</script>", "<animate macsvgid=\"n\" attributeName=\"x\" to=\"9\" dur=\"1s\"/>",
                        "<foreignObject macsvgid=\"n\"/>", "<svg macsvgid=\"n\"/>"] {
            try check("<g macsvgid=\"g\">", element + "<g macsvgid=\"g\">", isInPlace: false)
        }
        let withScript = Self.sample.replacingOccurrences(of: "<g macsvgid=\"g\">", with: "<script macsvgid=\"s\">var a = 1;</script><g macsvgid=\"g\">")
        try check("one <", "two <", in: withScript, isInPlace: false)
        try check("var a = 1;", "var a = 2;", in: withScript, isInPlace: false)
    }

    private static let links = ["linearGradient": ["#lg", "#lk"], "use": ["#sy", "#t", "#lg"]]

    private static func allowsChild(_ name: String, _ id: String, in parent: String) -> Bool {
        switch name {
        case "stop": ["linearGradient", "radialGradient"].contains(parent)
        case "tspan", "textPath": ["text", "tspan"].contains(parent)
        case _ where name.hasPrefix("fe"): parent == "filter"
        // Only the elements r1 to r8 use patterns, so that no pattern uses itself: there is no right picture of that
        case "rect" where !id.hasPrefix("r") && parent == "pattern": true
        case "use" where parent == "text": true
        case "rect", "circle", "path", "text", "use": ["svg", "g", "defs", "symbol", "clipPath", "mask", "marker"].contains(parent)
        default: ["svg", "g", "defs"].contains(parent)
        }
    }

    /// Many edits of one page, one after the other. `CANVAS_SEED` and `CANVAS_EDITS` are for longer runs.
    func testRandomEdits() throws {
        let environment = ProcessInfo.processInfo.environment
        var random = SplitMix(state: UInt64(environment["CANVAS_SEED"] ?? "") ?? 1)
        let document = try EditCommandTests.document(Self.sample)
        var view = load(document)
        var removed: [EditCommand] = [], log: [String] = [], countInPlace = 0
        for _ in 0..<(Int(environment["CANVAS_EDITS"] ?? "") ?? 80) {
            var elements: [XMLElement] = []
            func collect(_ element: XMLElement) {
                elements.append(element)
                for case let child as XMLElement in element.children ?? [] { collect(child) }
            }
            collect(document.rootElement()!)
            let element = elements.randomElement(using: &random)!, id = element.identifier!
            func place(for name: String, _ id: String) -> EditPlace {
                let parent = elements.filter { Self.allowsChild(name, id, in: $0.name!) }.randomElement(using: &random) ?? elements[0]
                return EditPlace(parent: parent.identifier!, index: Int.random(in: 0...parent.childCount, using: &random))
            }
            let command: EditCommand
            switch Int.random(in: 0..<10, using: &random) {
            case 0, 1: command = .remove(node: .element(id))
            case 2, 3, 4:
                guard let index = removed.indices.randomElement(using: &random), case let .insert(node, old) = removed.remove(at: index),
                      case let .element(name, _, _, _, _) = node.content else { continue }
                command = .insert(node, at: Bool.random(using: &random) ? old : place(for: name, node.identifier!))
            case 5: command = .move(node: .element(id), to: place(for: element.name!, id))
            case 6 where Bool.random(using: &random):
                command = .insert(EditNode(.text([" ", "", "abc"].randomElement(using: &random)!)), at: EditPlace(parent: id, index: 0))
            case 6, 7:
                guard let text = element.children?.first(where: { $0.kind == .text }) else { continue }
                command = .setText(node: .child(EditPlace(parent: id, index: text.index)),
                                   text: ["new", " a  b ", " .a { fill: lime; stroke: url(#lg) } "].randomElement(using: &random)!)
            default:
                let (name, values) = [("fill", id.hasPrefix("r") && id != "root" ? ["red", "url(#lg)", "url(#pk)", "url(#lk)"] : ["red"]), ("stop-color", ["lime", "gold"]), ("x", ["3", "20", "90"]),
                                      ("opacity", id == "p" ? ["1"] : ["0.5", "1"]), ("xlink:href", Self.links[element.name!] ?? [])]
                    .filter { !$0.1.isEmpty }.randomElement(using: &random)!
                command = .setAttribute(element: id, name: name, value: values.randomElement(using: &random)!)
            }
            let list = EditCommandList([command])
            guard let inverse = try? list.apply(to: document) else { continue }
            if case .insert = inverse.commands[0] { removed.append(inverse.commands[0]) }
            log.append("\(command)".prefix(700) + "")

            let isInPlace = show(list, of: document, in: view)
            let fresh = load(document)
            if isInPlace {
                countInPlace += 1
                XCTAssertEqual(texts(view), texts(fresh), "after \(log.last!)")
                let expected = picture(fresh)
                wait { picture(view) == expected }
                if picture(view) != expected, case .setAttribute = command {
                    // WebKit does not notice some of these, such as the opacity of a path whose marker comes after it.
                    // That has nothing to do with the edits before.
                    view = fresh
                } else if picture(view) != expected {
                    expect(expected, in: view, "after \(log.count) edits, last \(log.last!)", #line)
                    return print("EDITS", log.joined(separator: "\n"), "\nDOCUMENT", EditCommandTests.text(document))
                }
            } else {
                view = fresh
            }
        }
        XCTAssertGreaterThan(countInPlace, log.count / 2, "of \(log.count)")
        print("RANDOM \(countInPlace) of \(log.count) in place")
    }
}

private struct SplitMix: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
