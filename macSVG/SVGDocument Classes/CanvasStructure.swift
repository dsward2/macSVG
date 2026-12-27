//
//  CanvasStructure.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import WebKit

/// Adds shapes to the page on the canvas, removes them and moves them to other places, without loading the page
/// again. Loading it would interrupt a drag or a drawing, and start animations and scripts again.
@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
@objc(MacSVGCanvasStructure)
final class CanvasStructure: NSObject {
    private static let svgNamespace = "http://www.w3.org/2000/svg"
    private static let xmlNamespace = "http://www.w3.org/XML/1998/namespace"
    private static let xmlnsNamespace = "http://www.w3.org/2000/xmlns/"

    /// Elements that show the same when they are added later as when the page is loaded with them. Not images,
    /// because they load later, and not what other elements refer to, such as gradients.
    private static let shapes: Set<String> = [
        "rect", "circle", "ellipse", "line", "polyline", "polygon", "path", "text", "tspan", "textPath", "use",
        "g", "a", "title", "desc"
    ]
    /// Shapes can be added to these. In others, such as `<defs>` or `<clipPath>`, they have an effect elsewhere.
    private static let containers: Set<String> = ["svg", "g", "a"]
    private static let linkNames = ["href", "xlink:href"]
    private static let animations: Set<String> = ["animate", "animateColor", "animateMotion", "animateTransform", "set"]

    /// Shows the elements that the commands have added to `document`, removed from it or moved in it.
    /// Returns false if that is not possible. Then the page has to be loaded again, because a part can have changed.
    ///
    /// - Parameter withAnimations: false if the page was loaded without the animation elements of the document.
    @objc(showCommands:ofXMLDocument:inPage:withAnimations:)
    static func show(_ commands: EditCommandList, of document: XMLDocument, in page: DOMDocument, withAnimations: Bool) -> Bool {
        guard let changes = commands.elementChanges, let root = page.documentElement, root.tagName == "svg",
              page.getElementsByTagName("script").length == 0 else { return false }   // scripts can have changed the page

        let elements = document.elements(withIDs: changes.added)
        let structure = CanvasStructure(page: page, withAnimations: withAnimations)
        return structure.remove(changes.removed)
            && structure.add(elements)
            && !structure.hasReferencesToChangedElements()
    }

    /// Shows changed images also where `<use>` elements repeat them. WebKit does not do that by itself for
    /// `preserveAspectRatio`, and on macOS 14 also not for another picture.
    /// Returns false if the page has to be loaded again.
    @objc(showImagesAgain:withChangedAspectRatio:inPage:)
    static func showAgain(_ images: [DOMElement], withChangedAspectRatio: Bool, in page: DOMDocument) -> Bool {
        let structure = CanvasStructure(page: page, withAnimations: true)
        return structure.showAgain(images, withChangedAspectRatio: withChangedAspectRatio)
    }

    private let page: DOMDocument
    private let withAnimations: Bool
    /// The `id` of each element that was added, removed or moved
    private var changedIDs: Set<String> = []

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
            _ = element.parent?.removeChild(element)
        }
        return true
    }

    private func canRemove(_ element: DOMElement) -> Bool {
        guard element.namespaceURI == Self.svgNamespace, let name = element.localName, Self.shapes.contains(name) else { return false }
        if let id = element.getAttribute("id"), !id.isEmpty { changedIDs.insert(id) }
        return children(of: element).allSatisfy { child in (child as? DOMElement).map(canRemove) ?? true }
    }

    private func isInContainers(_ node: DOMNode) -> Bool {
        sequence(first: node, next: \.parent).allSatisfy { node in
            node is DOMDocument || Self.containers.contains(node.nodeName)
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
        let name = "\(EditNode.identifierName)=\"\(id.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\""
        guard let pageParent = page.querySelector("[\(name)]"), isInContainers(pageParent) else { return false }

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
                guard let source = Self.withWhiteSpace(child), let new = makeElement(source) else { return false }
                _ = pageParent.insert(before: new, refChild: next)
                next = new
            }
            // Otherwise the page does not have it, such as an animation while animations are off
        }
        return true
    }

    /// `XMLNode` hides the white space between two `<tspan>` elements, but the page needs it. So this reads the
    /// element again. The new one also has the namespaces that the element has from its parents.
    private static func withWhiteSpace(_ element: XMLElement) -> XMLElement? {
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
        guard source.uri == Self.svgNamespace, let name = source.name, Self.shapes.contains(name),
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
        if let id = element.getAttribute("id"), !id.isEmpty { changedIDs.insert(id) }

        for child in source.children ?? [] {
            switch child {
            case let child as XMLElement:
                if !withAnimations && Self.animations.contains(child.name ?? "") { continue }
                guard let new = makeElement(child) else { return nil }
                _ = element.appendChild(new)
            default:
                if child.kind == .text { _ = element.appendChild(page.createTextNode(child.stringValue ?? "")) }
            }
        }
        return element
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

    private func elements(_ selector: String) -> [DOMElement] {
        guard let list = page.querySelectorAll(selector) else { return [] }
        return (0..<list.length).compactMap { list.item($0) as? DOMElement }
    }

    private func children(of node: DOMNode) -> [DOMNode] {
        Array(sequence(first: node.firstChild, next: { $0?.nextSibling }).prefix { $0 != nil }.compactMap { $0 })
    }
}
