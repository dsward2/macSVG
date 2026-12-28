//
//  EditCommand.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// One change to an SVG document, as plain values: it can be stored for Undo, or sent as a message.
///
/// A command names elements by `macsvgid` and never holds an XML object, because Undo and Redo replace
/// those. `apply(to:)` changes the XML only.
enum EditCommand: Codable, Hashable, Sendable {
    /// Sets an attribute, or removes it if `value` is nil. A name such as `xmlns:xlink` declares a namespace.
    /// `position` is the place for an attribute that the element does not have yet: nil adds it at the end.
    case setAttribute(element: String, name: String, value: String?, position: Int? = nil)

    /// Changes the tag name of an element.
    case setName(element: String, name: String)

    /// Changes the text of a text, CDATA, comment or processing instruction node.
    case setText(node: EditNodeReference, text: String)

    /// Adds a node with everything in it. Each element in it needs a `macsvgid` that is not in the document.
    case insert(EditNode, at: EditPlace)

    case remove(node: EditNodeReference)

    /// Moves a node with everything in it. `to` is its place after the move, so count without the node itself.
    case move(node: EditNodeReference, to: EditPlace)
}

/// A place among the child nodes of an element. Text and comments count too, but not white space
/// that `XMLNode` hides, see `EditNode`.
struct EditPlace: Codable, Hashable, Sendable {
    /// The `macsvgid` of the element, or nil for the top level of the document, outside the root element.
    var parent: String?
    var index: Int
}

/// Names a node. Only elements have a `macsvgid`, so other nodes are named by their place.
enum EditNodeReference: Codable, Hashable, Sendable {
    case element(String)
    case child(EditPlace)
}

/// A node with everything in it, but without its place.
///
/// This is not XML text, because parsing joins text nodes that are side by side. Then the places
/// in other commands would name the wrong nodes.
struct EditNode: Codable, Hashable, Sendable {
    indirect enum Content: Codable, Hashable, Sendable {
        case element(name: String, namespaces: [EditAttribute], attributes: [EditAttribute], children: [EditNode], spaceAtEnd: String? = nil)
        case text(String)
        case cdata(String)
        case comment(String)
        case processingInstruction(name: String, text: String)
    }

    var content: Content

    /// White space that a parsed document has between nodes, such as line breaks, or a space between
    /// two `<tspan>` elements. `XMLNode` does not make text nodes of it: it hides it in the element, comment
    /// or processing instruction that follows, or in the parent (`spaceAtEnd`), and only writes it out.
    var spaceBefore: String?

    init(_ content: Content, spaceBefore: String? = nil) {
        self.content = content
        self.spaceBefore = spaceBefore
    }
}

struct EditAttribute: Codable, Hashable, Sendable {
    /// With its prefix, such as `xlink:href`. For a namespace, only the prefix, or "" for the default one.
    var name: String
    var value: String
}

/// Why a command cannot be used on a document. The document has not been changed.
enum EditCommandError: Error, Equatable {
    case noSuchNode
    case noSuchPlace
    /// The new name is not a valid XML name.
    case invalidName(String)
    /// The text cannot be written as XML, such as "--" in a comment, or a control character.
    case invalidText
    /// `macsvgid` names the element in other commands, so it must stay the same.
    case identifierCannotChange
    case missingIdentifier
    case identifierInUse(String)
    /// An element has no text of its own. Change the text nodes in it.
    case elementHasNoText
    /// The document needs exactly one root element, and only comments and processing instructions beside it.
    case notAllowedAtTopLevel
    case cannotMoveIntoItself
    /// The node is of a kind that a command cannot hold, such as a document type declaration.
    case unsupportedNode
}

// MARK: - Applying

extension EditCommand {
    /// Changes the document, and returns the command that changes it back.
    /// With an `index`, a long list does not search the document for each element.
    func apply(to document: XMLDocument, index: ElementIndex? = nil) throws -> EditCommand {
        switch self {
        case let .setAttribute(id, name, value, position):
            guard name != EditNode.identifierName else { throw EditCommandError.identifierCannotChange }
            guard EditNode.isValidName(name) else { throw EditCommandError.invalidName(name) }
            guard EditNode.isValidText(value ?? "") else { throw EditCommandError.invalidText }
            guard let element = document.element(withID: id, index: index) else { throw EditCommandError.noSuchNode }
            let old = element.setAttribute(name, to: value, position: position)
            return .setAttribute(element: id, name: name, value: old?.value, position: value == nil ? old?.position : nil)

        case let .setName(id, name):
            guard EditNode.isValidName(name) else { throw EditCommandError.invalidName(name) }
            guard let element = document.element(withID: id, index: index) else { throw EditCommandError.noSuchNode }
            let old = element.name ?? ""
            element.name = name
            return .setName(element: id, name: old)

        case let .setText(reference, text):
            let node = try document.node(for: reference, index: index)
            guard node.kind != .element else { throw EditCommandError.elementHasNoText }
            guard [.text, .comment, .processingInstruction].contains(node.kind) else { throw EditCommandError.unsupportedNode }
            guard EditNode.isValidText(text, in: node.kind) else { throw EditCommandError.invalidText }
            let old = node.stringValue ?? ""
            node.stringValue = text
            return .setText(node: reference, text: old)

        case let .insert(content, place):
            let parent = try document.parent(for: place, index: index)
            guard (0...parent.childCount).contains(place.index) else { throw EditCommandError.noSuchPlace }
            if parent === document { try content.checkTopLevel() }
            let usedIDs = index?.identifiers ?? document.identifiers
            try content.check { usedIDs.contains($0) }
            let node = try content.makeNode()
            parent.insert(node, at: place.index)
            index?.add(node)
            return .remove(node: content.identifier.map(EditNodeReference.element) ?? .child(place))

        case let .remove(reference):
            let node = try document.node(for: reference, index: index)
            guard node !== document.rootElement() else { throw EditCommandError.notAllowedAtTopLevel }
            let place = try node.place()
            let content = try EditNode(node)
            try content.check { _ in false }    // otherwise the inverse could not be applied
            node.detach()
            index?.remove(node)
            return .insert(content, at: place)

        case let .move(reference, place):
            let node = try document.node(for: reference, index: index)
            let parent = try document.parent(for: place, index: index)
            let oldPlace = try node.place()
            guard sequence(first: parent, next: \.parent).allSatisfy({ $0 !== node }) else { throw EditCommandError.cannotMoveIntoItself }
            if (parent === document) != (node.parent === document) {
                guard node !== document.rootElement() else { throw EditCommandError.notAllowedAtTopLevel }
                if parent === document { try EditNode(node).checkTopLevel() }
            }
            let count = parent.childCount - (node.parent === parent ? 1 : 0)
            guard (0...count).contains(place.index) else { throw EditCommandError.noSuchPlace }
            node.detach()
            parent.insert(node, at: place.index)
            let id = (node as? XMLElement)?.identifier
            return .move(node: id.map(EditNodeReference.element) ?? .child(place), to: oldPlace)
        }
    }

    /// Applies the commands in order, and returns the commands that change the document back, also in order.
    /// If one of them cannot be used, the document stays as it was.
    /// `willApply` is called before each one, when the document is as the command expects it.
    static func apply(_ commands: [EditCommand], to document: XMLDocument,
                      willApply: (EditCommand, ElementIndex?) -> Void = { _, _ in }) throws -> [PlacedCommand] {
        var inverses: [PlacedCommand] = []
        let index = ElementIndex(document, for: commands)
        do {
            for command in commands {
                willApply(command, index)
                let inverse = try command.apply(to: document, index: index)
                inverses.append(PlacedCommand(inverse, in: document, index: index))
            }
        } catch {
            for inverse in inverses.reversed() {
                _ = try inverse.command.apply(to: document)
            }
            throw error
        }
        return inverses.reversed()
    }
}

extension EditCommand {
    /// If the commands only set or remove attributes: the names of the attributes, by the `macsvgid` of
    /// their element. Otherwise nil.
    static func attributesChanged(by commands: [EditCommand]) -> [String: Set<String>]? {
        var result: [String: Set<String>] = [:]
        for command in commands {
            guard case let .setAttribute(element, name, _, _) = command else { return nil }
            result[element, default: []].insert(name)
        }
        return result
    }
}

/// The elements of a document by their `macsvgid`, while a list of commands is applied.
final class ElementIndex {
    private var elements: [String: XMLElement]
    private let isComplete: Bool

    /// Returns nil if two elements have the same `macsvgid`: then only a search finds the right one.
    init?(_ document: XMLDocument, for commands: [EditCommand]) {
        if let changes = EditCommand.attributesChanged(by: commands) {
            elements = document.elements(withIDs: Set(changes.keys))
            isComplete = false
        } else {
            elements = [:]
            isComplete = true
            guard let root = document.rootElement(), addAll(in: root) else { return nil }
        }
    }

    subscript(id: String) -> XMLElement? { elements[id] }

    /// Nil if this does not hold all elements.
    var identifiers: Dictionary<String, XMLElement>.Keys? { isComplete ? elements.keys : nil }

    fileprivate func add(_ node: XMLNode) {
        if let element = node as? XMLElement { _ = addAll(in: element) }
    }

    fileprivate func remove(_ node: XMLNode) {
        guard let element = node as? XMLElement else { return }
        element.forEachElement { element in
            if let id = element.identifier { elements[id] = nil }
        }
    }

    private func addAll(in element: XMLElement) -> Bool {
        var isUnique = true
        element.forEachElement { element in
            guard let id = element.identifier else { return }
            if elements.updateValue(element, forKey: id) != nil { isUnique = false }
        }
        return isUnique
    }
}

// MARK: - Content of nodes

extension EditNode {
    static let identifierName = "macsvgid"

    init(_ node: XMLNode) throws {
        switch node.kind {
        case .element:
            guard let element = node as? XMLElement else { throw EditCommandError.unsupportedNode }
            let space = element.hiddenSpace
            self.init(.element(
                name: element.name ?? "",
                namespaces: (element.namespaces ?? []).map(EditAttribute.init),
                attributes: (element.attributes ?? []).map(EditAttribute.init),
                children: try (element.children ?? []).map { try EditNode($0) },
                spaceAtEnd: space.atEnd), spaceBefore: space.before)
        case .text:
            // XMLNode does not tell in any other way. In plain text, "<" is escaped.
            let isCDATA = node.xmlString(options: .nodePreserveCDATA).hasPrefix("<![CDATA[")
            self.init(isCDATA ? .cdata(node.stringValue ?? "") : .text(node.stringValue ?? ""))
        case .comment:
            self.init(.comment(node.stringValue ?? ""), spaceBefore: node.hiddenSpaceBefore)
        case .processingInstruction:
            self.init(.processingInstruction(name: node.name ?? "", text: node.stringValue ?? ""), spaceBefore: node.hiddenSpaceBefore)
        default:
            throw EditCommandError.unsupportedNode
        }
    }

    /// The `macsvgid`, if this is an element that has one.
    var identifier: String? {
        guard case let .element(_, _, attributes, _, _) = content else { return nil }
        return attributes.first { $0.name == Self.identifierName }?.value
    }

    /// The `macsvgid` of this element and of all elements in it.
    var elementIDs: Set<String> {
        guard case let .element(_, _, _, children, _) = content else { return [] }
        return children.reduce(into: Set([identifier].compactMap { $0 })) { $0.formUnion($1.elementIDs) }
    }

    var isText: Bool { text != nil }

    /// Nil if this is not a text
    var text: String? {
        switch content {
        case let .text(text), let .cdata(text): text
        default: nil
        }
    }

    /// The nodes of a whole document: one root element, and comments and processing instructions beside it.
    static func makeDocumentNodes(_ nodes: [EditNode]) throws -> [XMLNode] {
        var newIDs: Set<String> = []
        let roots = nodes.filter { if case .element = $0.content { true } else { false } }
        guard roots.count == 1 else { throw EditCommandError.notAllowedAtTopLevel }
        return try nodes.map { node in
            if node != roots[0] { try node.checkTopLevel() }
            try node.check(newIDs: &newIDs, isUsed: { _ in false })
            return try node.makeNode()
        }
    }

    fileprivate func makeNode() throws -> XMLNode {
        switch content {
        case let .element(name, namespaces, attributes, children, spaceAtEnd):
            let element: XMLElement
            if spaceBefore != nil || spaceAtEnd != nil {
                element = try Self.parsedNode("<e>\(Self.markup(spaceAtEnd))</e>", spaceBefore: spaceBefore) as! XMLElement
                element.name = name
            } else {
                element = OutlineXMLElement(name: name)
            }
            for namespace in namespaces {
                element.addNamespace(XMLNode.namespace(withName: namespace.name, stringValue: namespace.value) as! XMLNode)
            }
            for attribute in attributes {
                element.addAttribute(XMLNode.attribute(withName: attribute.name, stringValue: attribute.value) as! XMLNode)
            }
            for child in children {
                element.addChild(try child.makeNode())
            }
            return element
        case let .text(text):
            return XMLNode.text(withStringValue: text) as! XMLNode
        case let .cdata(text):
            let node = XMLNode(kind: .text, options: .nodeIsCDATA)
            node.stringValue = text
            return node
        case let .comment(text):
            guard spaceBefore != nil else { return XMLNode.comment(withStringValue: text) as! XMLNode }
            let node = try Self.parsedNode("<!--c-->", spaceBefore: spaceBefore)
            node.stringValue = text
            return node
        case let .processingInstruction(name, text):
            guard spaceBefore != nil else { return XMLNode.processingInstruction(withName: name, stringValue: text) as! XMLNode }
            let node = try Self.parsedNode("<?p t?>", spaceBefore: spaceBefore)
            node.name = name
            node.stringValue = text
            return node
        }
    }

    /// Only parsing makes nodes with hidden white space.
    private static func parsedNode(_ xml: String, spaceBefore: String?) throws -> XMLNode {
        let document = try OutlineXMLDocument(xmlString: "<w>\(markup(spaceBefore))\(xml)</w>", options: .nodePreserveWhitespace)
        guard let node = document.rootElement()?.child(at: 0) else { throw EditCommandError.invalidText }
        node.detach()
        return node
    }

    private static func markup(_ space: String?) -> String {
        (space ?? "").unicodeScalars.map { "&#\($0.value);" }.joined()
    }

    fileprivate func checkTopLevel() throws {
        switch content {
        case .comment, .processingInstruction: return
        case .element, .text, .cdata: throw EditCommandError.notAllowedAtTopLevel
        }
    }

    /// Checks that this can be written as XML, and that each element has its own identifier.
    fileprivate func check(isUsed: (String) -> Bool) throws {
        var newIDs: Set<String> = []
        try check(newIDs: &newIDs, isUsed: isUsed)
    }

    private func check(newIDs: inout Set<String>, isUsed: (String) -> Bool) throws {
        guard Self.isSpace(spaceBefore) else { throw EditCommandError.invalidText }
        switch content {
        case let .element(name, namespaces, attributes, children, spaceAtEnd):
            for name in [name] + attributes.map(\.name) where !Self.isValidName(name) {
                throw EditCommandError.invalidName(name)
            }
            for prefix in namespaces.map(\.name) where !prefix.isEmpty && (prefix.contains(":") || !Self.isValidName(prefix)) {
                throw EditCommandError.invalidName(prefix)
            }
            guard Self.isSpace(spaceAtEnd), (namespaces + attributes).allSatisfy({ Self.isValidText($0.value) }) else {
                throw EditCommandError.invalidText
            }
            guard let identifier, !identifier.isEmpty else { throw EditCommandError.missingIdentifier }
            guard !isUsed(identifier), newIDs.insert(identifier).inserted else { throw EditCommandError.identifierInUse(identifier) }
            for child in children {
                try child.check(newIDs: &newIDs, isUsed: isUsed)
            }
        case let .processingInstruction(name, text):
            guard Self.isValidName(name) else { throw EditCommandError.invalidName(name) }
            guard Self.isValidText(text, in: .processingInstruction) else { throw EditCommandError.invalidText }
        case let .text(text), let .cdata(text):
            guard spaceBefore == nil, Self.isValidText(text) else { throw EditCommandError.invalidText }
        case let .comment(text):
            guard Self.isValidText(text, in: .comment) else { throw EditCommandError.invalidText }
        }
    }

    private static func isSpace(_ text: String?) -> Bool {
        (text ?? "").unicodeScalars.allSatisfy { " \t\n\r".unicodeScalars.contains($0) }
    }

    fileprivate static func isValidText(_ text: String, in kind: XMLNode.Kind = .text) -> Bool {
        let isAllowed = text.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 ? scalar.value != 0xFFFE && scalar.value != 0xFFFF : "\t\n\r".unicodeScalars.contains(scalar)
        }
        switch kind {
        case .comment: return isAllowed && !text.contains("--") && !text.hasSuffix("-")
        case .processingInstruction: return isAllowed && !text.contains("?>")
        default: return isAllowed
        }
    }

    // Kept, because making it for each command would slow down a drag of many elements
    private static let namePattern = /[\p{L}_][\p{L}\p{M}\p{N}_.\-·]*(:[\p{L}_][\p{L}\p{M}\p{N}_.\-·]*)?/

    fileprivate static func isValidName(_ name: String) -> Bool {
        name.wholeMatch(of: namePattern) != nil
    }
}

private extension EditAttribute {
    init(_ node: XMLNode) {
        self.init(name: node.name ?? "", value: node.stringValue ?? "")
    }
}

// MARK: - Hidden white space

extension XMLNode {
    /// For an element, comment or processing instruction, see `EditNode.spaceBefore`.
    var hiddenSpaceBefore: String? {
        let space = xmlString.prefix { $0 != "<" }
        return space.isEmpty ? nil : String(space)
    }
}

extension XMLElement {
    /// See `EditNode.spaceBefore`.
    var hiddenSpace: (before: String?, atEnd: String?) {
        // Without its content, the element is written as space, start tag, space, end tag
        guard let shell = copy() as? XMLElement else { return (nil, nil) }
        shell.setChildren(nil)
        shell.attributes = nil
        shell.namespaces = nil
        let atEnd = shell.xmlString.drop { $0 != ">" }.dropFirst().prefix { $0 != "<" }
        return (shell.hiddenSpaceBefore, atEnd.isEmpty ? nil : String(atEnd))
    }
}

// MARK: - Finding and changing XML nodes

extension XMLDocument {
    /// Finds many elements in one pass.
    @objc(elementsWithMacsvgids:)
    func elements(withIDs ids: Set<String>) -> [String: XMLElement] {
        var result: [String: XMLElement] = [:]
        guard !ids.isEmpty else { return result }
        _ = rootElement()?.first { element in
            if let id = element.identifier, ids.contains(id), result[id] == nil { result[id] = element }
            return result.count == ids.count
        }
        return result
    }
}

extension XMLDocument {
    func element(withID id: String, index: ElementIndex?) -> XMLElement? {
        index?[id] ?? rootElement()?.first { $0.identifier == id }
    }

    fileprivate var identifiers: Dictionary<String, XMLElement>.Keys {
        var result: [String: XMLElement] = [:]
        rootElement()?.forEachElement { element in
            if let id = element.identifier { result[id] = element }
        }
        return result.keys
    }

    func parent(for place: EditPlace, index: ElementIndex?) throws -> XMLNode {
        guard let id = place.parent else { return self }
        guard let element = element(withID: id, index: index) else { throw EditCommandError.noSuchPlace }
        return element
    }

    func node(for reference: EditNodeReference, index: ElementIndex?) throws -> XMLNode {
        switch reference {
        case let .element(id):
            guard let element = element(withID: id, index: index) else { throw EditCommandError.noSuchNode }
            return element
        case let .child(place):
            let parent = try parent(for: place, index: index)
            guard (0..<parent.childCount).contains(place.index), let node = parent.child(at: place.index) else {
                throw EditCommandError.noSuchNode
            }
            return node
        }
    }
}

extension XMLNode {
    func place() throws -> EditPlace {
        if parent is XMLDocument { return EditPlace(parent: nil, index: index) }
        guard let id = (parent as? XMLElement)?.identifier else { throw EditCommandError.missingIdentifier }
        return EditPlace(parent: id, index: index)
    }
}

private extension XMLNode {
    func insert(_ node: XMLNode, at index: Int) {
        if let element = self as? XMLElement {
            element.insertChild(node, at: index)
        } else if let document = self as? XMLDocument {
            document.insertChild(node, at: index)
        }
    }
}

extension XMLElement {
    /// The `macsvgid`.
    var identifier: String? {
        attribute(forName: EditNode.identifierName)?.stringValue
    }

    /// The `macsvgid` of this element and of all elements in it.
    var elementIDs: Set<String> {
        var result: Set<String> = []
        forEachElement { element in
            if let id = element.identifier { result.insert(id) }
        }
        return result
    }

    /// The value of an attribute, or of a namespace such as `xmlns:xlink`.
    func attributeValue(_ name: String) -> String? {
        if let attribute = attribute(forName: name) { return attribute.stringValue ?? "" }
        guard name == "xmlns" || name.hasPrefix("xmlns:") else { return nil }
        let prefix = String(name.dropFirst("xmlns:".count))
        return namespaces?.first { ($0.name ?? "") == prefix }.map { $0.stringValue ?? "" }
    }
}

private extension XMLElement {
    /// This element and all elements in it, in document order.
    func forEachElement(_ body: (XMLElement) -> Void) {
        body(self)
        for case let child as XMLElement in children ?? [] {
            child.forEachElement(body)
        }
    }

    /// The first element, in document order, that passes the test.
    func first(where test: (XMLElement) -> Bool) -> XMLElement? {
        if test(self) { return self }
        for case let child as XMLElement in children ?? [] {
            if let found = child.first(where: test) { return found }
        }
        return nil
    }

    /// Returns the old value and position, or nil if there was no such attribute.
    func setAttribute(_ name: String, to value: String?, position: Int?) -> (value: String, position: Int)? {
        let isNamespace = (name == "xmlns" || name.hasPrefix("xmlns:")) && attribute(forName: name) == nil
        let nodeName = isNamespace ? String(name.dropFirst("xmlns:".count)) : name
        let nodes = (isNamespace ? namespaces : attributes) ?? []
        let oldPosition = nodes.firstIndex { ($0.name ?? "") == nodeName }
        let old = oldPosition.map { (value: nodes[$0].stringValue ?? "", position: $0) }

        func remove(_ node: XMLNode) {
            if isNamespace { removeNamespace(forPrefix: node.name ?? "") } else { node.detach() }
        }
        func add(_ node: XMLNode) {
            if isNamespace { addNamespace(node) } else { addAttribute(node) }
        }

        if let oldPosition {
            if let value { nodes[oldPosition].stringValue = value } else { remove(nodes[oldPosition]) }
        } else if let value {
            // XMLElement can only add at the end, so the ones that follow are added again
            let following = nodes.dropFirst(max(0, position ?? nodes.count))
            following.forEach(remove)
            add((isNamespace ? XMLNode.namespace(withName: nodeName, stringValue: value)
                : XMLNode.attribute(withName: nodeName, stringValue: value)) as! XMLNode)
            following.forEach(add)
        }
        return old
    }
}
