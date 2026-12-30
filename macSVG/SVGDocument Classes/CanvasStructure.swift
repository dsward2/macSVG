//
//  CanvasStructure.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import WebKit

/// Changes the page on the canvas without loading it again: adds, removes and moves shapes, images, gradients and
/// other elements, and changes texts and style sheets. Loading it would interrupt a drag or a drawing, and start
/// animations and scripts again.
@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
@objc(MacSVGCanvasStructure)
final class CanvasStructure: NSObject {
    private static let svgNamespace = "http://www.w3.org/2000/svg"
    private static let xmlNamespace = "http://www.w3.org/XML/1998/namespace"
    private static let xmlnsNamespace = "http://www.w3.org/2000/xmlns/"

    /// Elements that show the same when they are added later as when the page is loaded with them
    private static let shownElements: Set<String> = containers.union([
        "rect", "circle", "ellipse", "line", "polyline", "polygon", "path", "image", "use", "title", "desc", "style", "stop",
        "feBlend", "feColorMatrix", "feComposite", "feConvolveMatrix", "feDisplacementMap", "feDistantLight",
        "feDropShadow", "feFlood", "feFuncA", "feFuncB", "feFuncG", "feFuncR", "feGaussianBlur", "feMergeNode",
        "feMorphology", "feOffset", "fePointLight", "feSpotLight", "feTile", "feTurbulence"
    ]).subtracting(["svg"])
    /// Elements can be added to these.
    private static let containers: Set<String> = [
        "svg", "g", "a", "defs", "symbol", "text", "tspan", "textPath", "linearGradient", "radialGradient", "pattern",
        "clipPath", "mask", "marker", "filter", "feComponentTransfer", "feMerge", "feDiffuseLighting", "feSpecularLighting"
    ]
    /// Changes of other elements, and in other elements, can have an effect elsewhere.
    private static let shapes: Set<String> = [
        "rect", "circle", "ellipse", "line", "polyline", "polygon", "path", "image", "use", "title", "desc", "text", "tspan",
        "textPath", "g", "a"
    ]
    /// Elements that show their texts, or use them
    private static let withText: Set<String> = ["text", "tspan", "textPath", "a", "title", "desc", "style"]
    private static let linkNames = ["href", "xlink:href"]
    private static let animations: Set<String> = ["animate", "animateColor", "animateMotion", "animateTransform", "set"]

    /// Shows the elements that the commands have added to `document`, removed from it or moved in it.
    /// Returns false if that is not possible. Then the page has to be loaded again, because a part can have changed.
    ///
    /// - Parameter withAnimations: false if the page was loaded without the animation elements of the document.
    @objc(showCommands:ofXMLDocument:inPage:withAnimations:)
    static func show(_ commands: EditCommandList, of document: XMLDocument, in page: DOMDocument, withAnimations: Bool) -> Bool {
        guard let changes = commands.pageChanges, let root = page.documentElement, root.tagName == "svg",
              page.getElementsByTagName("script").length == 0 else { return false }   // scripts can have changed the page

        let elements = document.elements(withIDs: changes.added)
        let structure = CanvasStructure(page: page, withAnimations: withAnimations)
        guard structure.remove(changes.removed)
            && structure.add(elements)
            && structure.showTexts(of: document.elements(withIDs: changes.texts.union(structure.idsWithChangedText)))
            && !structure.hasReferencesToChangedElements() else { return false }
        structure.drawAgain()
        return true
    }

    /// Shows changed images also where `<use>` elements repeat them. WebKit does not do that by itself for
    /// `preserveAspectRatio`, and on macOS 14 also not for another picture.
    /// Returns false if the page has to be loaded again.
    @objc(showImagesAgain:withChangedAspectRatio:inPage:)
    static func showAgain(_ images: [DOMElement], withChangedAspectRatio: Bool, in page: DOMDocument) -> Bool {
        let structure = CanvasStructure(page: page, withAnimations: true)
        return structure.showAgain(images, withChangedAspectRatio: withChangedAspectRatio)
    }

    /// Asks for a picture again that a server has refused.
    static func loadImagesAgain(from url: URL, in page: DOMDocument) {
        let structure = CanvasStructure(page: page, withAnimations: true)
        let images = structure.elements("image, feImage").filter { element in
            linkNames.contains { name in
                guard let link = element.getAttribute(name), !link.isEmpty else { return false }
                return link == url.absoluteString || URL(string: link)?.absoluteURL == url
            }
        }
        images.forEach(structure.setLinkAgain)
        _ = structure.showAgain(images.filter { $0.nodeName == "image" }, withChangedAspectRatio: false)
    }

    /// Call after a gradient or pattern uses another one: what uses it does not always notice.
    @objc(drawPageAgain:)
    static func drawAgain(_ page: DOMDocument) {
        let structure = CanvasStructure(page: page, withAnimations: true)
        structure.needsDrawingAgain = true
        structure.drawAgain()
    }

    /// Call after the `id` of an element in the page was changed: what uses it does not always notice.
    /// Returns false if the page has to be loaded again.
    @objc(showIdentifier:insteadOf:inPage:)
    static func showIdentifier(_ id: String, insteadOf oldID: String, in page: DOMDocument) -> Bool {
        let structure = CanvasStructure(page: page, withAnimations: true)
        structure.changedIDs = Set([id, oldID].filter { !$0.isEmpty })
        if structure.hasReferencesToChangedElements() { return false }
        structure.needsDrawingAgain = structure.isAnyChangedIDUsed()
        structure.drawAgain()
        return true
    }

    private let page: DOMDocument
    private let withAnimations: Bool
    /// The `id` of each element that was added, removed or moved
    private var changedIDs: Set<String> = []
    /// The `macsvgid` of each text element that has other children now
    private var idsWithChangedText: Set<String> = []
    private var needsDrawingAgain = false
    /// The `macsvgid` of elements, if it is enough to draw these again
    private var idsToDrawAgain: Set<String> = []

    private init(page: DOMDocument, withAnimations: Bool) {
        self.page = page
        self.withAnimations = withAnimations
    }

    // MARK: Removing

    private func remove(_ identifiers: Set<String>) -> Bool {
        guard !identifiers.isEmpty else { return true }
        var found: [String: DOMElement] = [:]
        for element in elements("[\(EditNode.identifierName)]") {
            if let id = element.getAttribute(EditNode.identifierName), identifiers.contains(id), found[id] == nil { found[id] = element }
        }
        guard found.count == identifiers.count else { return false }

        for element in found.values {
            guard let parent = element.parent, isInContainers(parent), canRemove(element) else { return false }
        }
        for element in found.values {
            if let parent = element.parent as? DOMElement { childrenChanged(in: parent) }
            _ = element.parent?.removeChild(element)
        }
        return true
    }

    private func canRemove(_ element: DOMElement) -> Bool {
        guard element.namespaceURI == Self.svgNamespace, let name = element.localName, Self.shownElements.contains(name),
              name != "style" || Self.canChange(styleSheet: element.textContent) else { return false }
        if !Self.shapes.contains(name) { needsDrawingAgain = true }
        if let id = element.getAttribute("id"), !id.isEmpty { changedIDs.insert(id) }
        return children(of: element).allSatisfy { child in (child as? DOMElement).map(canRemove) ?? true }
    }

    private func isInContainers(_ node: DOMNode) -> Bool {
        sequence(first: node, next: \.parent).allSatisfy { node in
            node is DOMDocument || Self.containers.contains(node.nodeName)
        }
    }

    private func childrenChanged(in element: DOMElement) {
        if !isInShapes(element) { needsDrawingAgain = true }
        guard let id = element.getAttribute(EditNode.identifierName), Self.withText.contains(element.localName ?? "") else { return }
        idsWithChangedText.insert(id)
    }

    private func isInShapes(_ node: DOMNode) -> Bool {
        sequence(first: node, next: \.parent).allSatisfy { node in
            node is DOMDocument || node.nodeName == "svg" || Self.shapes.contains(node.nodeName)
        }
    }

    // MARK: Adding

    private func add(_ added: [String: XMLElement]) -> Bool {
        var parents: [String: XMLElement] = [:]
        for element in added.values {
            guard let parent = element.parent as? XMLElement, let id = parent.identifier else { return false }
            // An element that was added inside another new one comes with it
            let isInside = sequence(first: parent as XMLNode, next: \.parent).contains { node in
                ((node as? XMLElement)?.identifier).map { added[$0] != nil } ?? false
            }
            if !isInside { parents[id] = parent }
        }
        return parents.allSatisfy { id, parent in add(added, to: parent, withID: id) }
    }

    private func add(_ added: [String: XMLElement], to parent: XMLElement, withID id: String) -> Bool {
        guard let pageParent = pageElement(withID: id), isInContainers(pageParent) else { return false }
        childrenChanged(in: pageParent)

        var pageChildren: [String: DOMNode] = [:]
        var next: DOMNode?
        for case let child as DOMElement in children(of: pageParent) {
            if let id = child.getAttribute(EditNode.identifierName), !id.isEmpty { pageChildren[id] = child }
            if child.getAttribute("id") == "_macsvg_top_group" { next = child }    // the handles stay in front
        }

        // From the last child, so that the next one is there already
        for case let child as XMLElement in (parent.children ?? []).reversed() {
            guard let id = child.identifier else { continue }
            if let pageChild = pageChildren[id] {
                next = pageChild
            } else if added[id] != nil {
                guard let source = Self.withNamespaces(child), let new = makeElement(source) else { return false }
                _ = pageParent.insert(before: new, refChild: next)
                next = new
            }
            // Otherwise the page does not have it, such as an animation while animations are off
        }
        return true
    }

    /// A copy that also has the namespaces that the element has from its parents
    private static func withNamespaces(_ element: XMLElement) -> XMLElement? {
        var namespaces: [String: String] = [:]
        for case let ancestor as XMLElement in sequence(first: element as XMLNode, next: \.parent) {
            for namespace in ancestor.namespaces ?? [] {
                let prefix = namespace.name ?? ""
                if namespaces[prefix] == nil { namespaces[prefix] = namespace.stringValue ?? "" }
            }
        }
        let wrapper = XMLElement(name: "wrapper")
        for (prefix, uri) in namespaces {
            if let namespace = XMLNode.namespace(withName: prefix, stringValue: uri) as? XMLNode { wrapper.addNamespace(namespace) }
        }
        let empty = wrapper.xmlString(options: .nodeExpandEmptyElement)
        guard let end = empty.range(of: "</wrapper>", options: .backwards) else { return nil }
        let text = empty[..<end.lowerBound] + element.xmlString(options: .nodePreserveCDATA) + empty[end.lowerBound...]
        let options: XMLNode.Options = [.nodePreserveWhitespace, .nodeLoadExternalEntitiesNever]
        let document = try? XMLDocument(xmlString: String(text), options: options)
        return document?.rootElement()?.children?.lazy.compactMap { $0 as? XMLElement }.first
    }

    private func makeElement(_ source: XMLElement) -> DOMElement? {
        guard source.uri == Self.svgNamespace, let name = source.name, Self.shownElements.contains(name),
              name != "image" || Self.isLoadedInPlace(image: source),
              name != "style" || Self.canChange(styleSheet: source.stringValue),
              let element = page.createElementNS(Self.svgNamespace, qualifiedName: name) else { return nil }

        for namespace in source.namespaces ?? [] {
            let prefix = namespace.name ?? ""
            element.setAttributeNS(Self.xmlnsNamespace, qualifiedName: prefix.isEmpty ? "xmlns" : "xmlns:\(prefix)",
                                   value: namespace.stringValue ?? "")
        }
        for attribute in source.attributes ?? [] {
            guard let name = attribute.name else { return nil }
            var uri: String?
            if let prefix = attribute.prefix, !prefix.isEmpty {
                uri = prefix == "xml" ? Self.xmlNamespace : attribute.uri ?? source.resolveNamespace(forName: name)?.stringValue
                if uri == nil { return nil }
            }
            element.setAttributeNS(uri, qualifiedName: name, value: attribute.stringValue ?? "")
        }
        if !Self.shapes.contains(name) { needsDrawingAgain = true }
        if let id = element.getAttribute("id"), !id.isEmpty { changedIDs.insert(id) }

        for part in parts(of: source) {
            switch part {
            case let .element(child):
                guard let new = makeElement(child) else { return nil }
                _ = element.appendChild(new)
            case let .text(text):
                _ = element.appendChild(page.createTextNode(text))
            }
        }
        return element
    }

    private enum Part {
        case element(XMLElement), text(String)
    }

    /// What the page has in an element. Where it matters, that includes the white space that `XMLNode` hides, such as
    /// between two `<tspan>` elements.
    private func parts(of source: XMLElement) -> [Part] {
        let withText = Self.withText.contains(source.name ?? "")
        var result: [Part] = []
        for child in source.children ?? [] {
            if child.kind == .text {
                result.append(.text(child.stringValue ?? ""))
                continue
            }
            let element = child as? XMLElement
            if withText, let space = element.map({ $0.hiddenSpace.before }) ?? child.hiddenSpaceBefore { result.append(.text(space)) }
            if let element, withAnimations || !Self.animations.contains(element.name ?? "") { result.append(.element(element)) }
        }
        if withText, let space = source.hiddenSpace.atEnd { result.append(.text(space)) }
        return result
    }

    /// Other pictures arrive later, so the page is loaded again for them.
    private static func isLoadedInPlace(image: XMLElement) -> Bool {
        (image.attributes ?? []).allSatisfy { attribute in
            attribute.localName != "href" || (attribute.stringValue ?? "").lowercased().hasPrefix("data:")
        }
    }

    // MARK: Texts

    /// Makes the texts of the elements in the page the same as in the document. The child elements stay as they are.
    private func showTexts(of elements: [String: XMLElement]) -> Bool {
        elements.allSatisfy { id, element in
            guard let name = element.name else { return false }
            guard Self.withText.contains(name) else {
                // Other elements do not show their texts, but a script or an element of HTML does
                return Self.shownElements.contains(name) || name == "svg" || Self.animations.contains(name)
            }
            guard let source = Self.withNamespaces(element), let pageElement = pageElement(withID: id) else { return false }
            if name == "style" {
                guard Self.canChange(styleSheet: pageElement.textContent), Self.canChange(styleSheet: source.stringValue) else { return false }
            } else {
                idsToDrawAgain.insert(id)       // the old places of letters can stay otherwise
            }
            return showTexts(of: source, in: pageElement)
        }
    }

    private func showTexts(of source: XMLElement, in pageElement: DOMElement) -> Bool {
        var pageChildren: [String: DOMNode] = [:]
        for child in children(of: pageElement) {
            if let id = (child as? DOMElement)?.getAttribute(EditNode.identifierName) {
                pageChildren[id] = child
            } else if !(child is DOMElement) {
                _ = pageElement.removeChild(child)
            }
        }
        var next: DOMNode?
        for part in parts(of: source).reversed() {
            switch part {
            case let .element(child):
                guard let id = child.identifier, let pageChild = pageChildren[id] else { return false }
                next = pageChild
            case let .text(text):
                guard let new = page.createTextNode(text) else { return false }
                _ = pageElement.insert(before: new, refChild: next)
                next = new
            }
        }
        return true
    }

    /// What a style sheet loads can arrive late or never, and its animations start with the page.
    private static func canChange(styleSheet: String?) -> Bool {
        let text = (styleSheet ?? "").lowercased()
        return !["@import", "@font-face", "keyframes", "animation", "transition", "\\"].contains(where: text.contains)
    }

    // MARK: Images

    private func showAgain(_ images: [DOMElement], withChangedAspectRatio: Bool) -> Bool {
        if withChangedAspectRatio && images.contains(where: isInPatternOrMask) { return false }

        var uses = elements("use")
        var changed = images
        while let element = changed.popLast() {
            // A <use> can also show a group with the image, or another <use>
            for case let shown as DOMElement in sequence(first: element as DOMNode, next: \.parent) {
                guard let id = shown.getAttribute("id"), !id.isEmpty else { continue }
                if elements("feImage").contains(where: { Self.link(of: $0, isTo: id) }) { return false }
                let found = uses.filter { Self.link(of: $0, isTo: id) }
                uses.removeAll { Self.link(of: $0, isTo: id) }
                found.forEach(setLinkAgain)
                changed += found
            }
        }
        return true
    }

    private func isInPatternOrMask(_ element: DOMElement) -> Bool {
        sequence(first: element as DOMNode, next: \.parent).contains { ["pattern", "mask"].contains($0.nodeName) }
    }

    private static func link(of element: DOMElement, isTo id: String) -> Bool {
        linkNames.contains { element.getAttribute($0) == "#\(id)" }
    }

    /// Setting the same value has no effect, so this removes it first.
    private func setLinkAgain(of element: DOMElement) {
        for name in Self.linkNames {
            guard let attribute = element.getAttributeNode(name), let value = attribute.value else { continue }
            let uri = attribute.namespaceURI
            element.removeAttribute(name)
            element.setAttributeNS(uri, qualifiedName: name, value: value)
        }
    }

    // MARK: References

    /// Can also be true for other text that looks like a reference.
    private func isAnyChangedIDUsed() -> Bool {
        elements("*").contains { element in
            var texts: [String] = element.localName == "style" ? [element.textContent ?? ""] : []
            if let attributes = element.attributes {
                texts += (0..<attributes.length).compactMap { attributes.item($0)?.nodeValue }
            }
            return texts.contains { text in text.contains("#") && changedIDs.contains { text.contains("#" + $0) } }
        }
    }

    /// The page follows a `<use>` by itself, but not text on a path or an image in a filter.
    /// An animation can start with an event of a shape.
    private func hasReferencesToChangedElements() -> Bool {
        guard !changedIDs.isEmpty else { return false }
        return elements("textPath, mpath, feImage, animate, animateColor, animateMotion, animateTransform, set").contains { element in
            for name in Self.linkNames {
                if let link = element.getAttribute(name), link.hasPrefix("#"), changedIDs.contains(String(link.dropFirst())) { return true }
            }
            return ["begin", "end"].contains { name in
                (element.getAttribute(name) ?? "").split(whereSeparator: { $0 == ";" || $0.isWhitespace }).contains { time in
                    changedIDs.contains { time.hasPrefix($0 + ".") }
                }
            }
        }
    }

    // MARK: The page

    /// What uses a gradient, a clip path and so on does not always notice that it is another one, or gone. So WebKit
    /// forgets how it draws the page, and begins again. The page, its pictures and its animations stay as they are.
    private func drawAgain() {
        guard needsDrawingAgain || !idsToDrawAgain.isEmpty, let root = page.documentElement, let style = page.createElementNS(Self.svgNamespace, qualifiedName: "style") else { return }
        let selector = needsDrawingAgain ? ":root > *" : idsToDrawAgain.map(Self.selector).joined(separator: ", ")
        _ = style.appendChild(page.createTextNode(selector + " { display: none !important; }"))
        _ = root.appendChild(style)
        // Reading a value applies the style sheet, but nothing is drawn yet
        _ = page.getComputedStyle(root.firstElementChild, pseudoElement: "")?.getPropertyValue("display")
        _ = root.removeChild(style)
    }

    private func pageElement(withID id: String) -> DOMElement? { page.querySelector(Self.selector(id)) }

    private static func selector(_ id: String) -> String {
        let id = id.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "[\(EditNode.identifierName)=\"\(id)\"]"
    }

    private func elements(_ selector: String) -> [DOMElement] {
        guard let list = page.querySelectorAll(selector) else { return [] }
        return (0..<list.length).compactMap { list.item($0) as? DOMElement }
    }

    private func children(of node: DOMNode) -> [DOMNode] {
        Array(sequence(first: node.firstChild, next: { $0?.nextSibling }).prefix { $0 != nil }.compactMap { $0 })
    }
}
