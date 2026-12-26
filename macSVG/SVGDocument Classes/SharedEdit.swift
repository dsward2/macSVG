//
//  SharedEdit.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import CryptoKit
import Foundation

/// Edit commands for the copies of other people, where something else can have changed.
///
/// `apply(to:)` gives the same result in all copies that are the same. It leaves out what is not possible anymore.
struct SharedEdit: Codable, Hashable, Sendable {
    private(set) var commands: [PlacedCommand]

    init(_ commands: [PlacedCommand] = []) {
        self.commands = commands
    }

    struct Result {
        /// The commands that were applied
        var commands: [EditCommand] = []
        /// The commands that change the document back, in the order to apply them
        var inverse: [EditCommand] = []
        /// What was left out, for a message
        var conflicts: [String] = []
    }

    /// Changes the document. Never fails: what someone else sent can be wrong.
    func apply(to document: XMLDocument) -> Result {
        let index = ElementIndex(document, for: commands.map(\.command))
        var result = Result()
        var changedTexts: Set<String?> = [], deleted: Set<String> = []

        for placed in commands {
            do {
                if case let .insert(node, _) = placed.command, let id = node.identifier, deleted.contains(id) { throw EditConflict.deleted }
                guard let command = try placed.command(for: document, index: index, rule: .share, changedTexts: &changedTexts) else {
                    if case let .remove(.element(id)) = placed.command { deleted.insert(id) }
                    continue
                }
                result.inverse.append(try command.apply(to: document, index: index))
                result.commands.append(command)
            } catch {
                let text = (error as? EditConflict ?? .notPossible).text
                if !result.conflicts.contains(text) { result.conflicts.append(text) }
                // The edit can have removed the element that this puts back changed, so without this the element is lost
                if case .insert = placed.command {
                    for inverse in result.inverse.reversed() { _ = try? inverse.apply(to: document) }
                    return Result(conflicts: result.conflicts)
                }
            }
        }
        result.inverse.reverse()
        return result
    }

    // MARK: - drags

    var changesOnlyAttributes: Bool {
        commands.allSatisfy { if case .setAttribute = $0.command { true } else { false } }
    }

    /// Adds a later edit. During a drag, values that nobody needs anymore are replaced. `inverse` has the commands that
    /// take back this edit, and then takes back both. Returns false if the edits must stay apart.
    mutating func merge(_ other: SharedEdit, inverse: inout [EditCommand], otherInverse: [EditCommand]) -> Bool {
        // Other edits expect the document as it is between them
        guard changesOnlyAttributes, other.changesOnlyAttributes else { return false }
        var last: [Attribute: Int] = [:]
        for (index, command) in commands.enumerated() {
            if let attribute = Attribute(command.command) { last[attribute] = index }
        }
        // otherInverse has the last change first
        for (placed, back) in zip(other.commands, otherInverse.reversed()) {
            guard case let .setAttribute(id, name, value, _) = placed.command else { continue }
            let attribute = Attribute(element: id, name: name)
            // An attribute that was removed in between is at another place, so then both are needed
            if value != nil, let index = last[attribute], case let .setAttribute(_, _, .some, position) = commands[index].command {
                commands[index].command = .setAttribute(element: id, name: name, value: value, position: position)
                continue
            }
            last[attribute] = commands.count
            commands.append(placed)
            inverse.insert(back, at: 0)
        }
        return true
    }

    private struct Attribute: Hashable {
        var element: String
        var name: String

        init(element: String, name: String) {
            self.element = element
            self.name = name
        }

        init?(_ command: EditCommand) {
            guard case let .setAttribute(element, name, _, _) = command else { return nil }
            self.init(element: element, name: name)
        }
    }
}

// MARK: - A complete copy

/// A whole document as a message. Not XML text: parsing would join texts that are side by side, and lose white space.
struct DocumentCopy: Codable, Hashable, Sendable {
    /// The XML declaration, the document type with its entities, and an empty root element
    private var frame: String
    private var isStandalone: Bool
    private var kind: UInt
    private var nodes: [EditNode]

    init(_ document: XMLDocument) throws {
        let empty = XMLDocument(rootElement: XMLElement(name: "svg"))
        empty.version = document.version
        empty.characterEncoding = document.characterEncoding
        // A copy of the XMLDTD would lose the entities
        frame = empty.xmlString.replacing("<svg>", with: (document.dtd?.declaration ?? "") + "<svg>", maxReplacements: 1)
        isStandalone = document.isStandalone
        kind = document.documentContentKind.rawValue
        nodes = try (document.children ?? []).map { try EditNode($0) }
    }

    func makeDocument() throws -> XMLDocument {
        let document = try OutlineXMLDocument(xmlString: frame, options: [.nodePreserveCDATA, .nodeLoadExternalEntitiesNever])
        document.isStandalone = isStandalone
        document.documentContentKind = XMLDocument.ContentKind(rawValue: kind) ?? .xml
        document.setChildren(try EditNode.makeDocumentNodes(nodes))
        return document
    }
}

private extension XMLDTD {
    var declaration: String {
        func quoted(_ text: String) -> String { text.contains("\"") ? "'\(text)'" : "\"\(text)\"" }
        var result = "<!DOCTYPE \(name ?? "svg")"
        if let publicID, !publicID.isEmpty {
            result += " PUBLIC \(quoted(publicID)) \(quoted(systemID ?? ""))"
        } else if let systemID, !systemID.isEmpty {
            result += " SYSTEM \(quoted(systemID))"
        }
        let contents = (children ?? []).map(\.xmlString).joined(separator: "\n")
        return result + (contents.isEmpty ? ">" : " [\n\(contents)\n]>")
    }
}

// MARK: - Fingerprint

extension XMLDocument {
    /// The same for two copies of a document in which edit commands work the same way.
    /// Leaves out hidden white space, see `EditNode`, because finding that is slow.
    var editFingerprint: Data {
        var hash = SHA256()
        var bytes: [UInt8] = []
        func add(_ count: Int) {
            withUnsafeBytes(of: UInt32(truncatingIfNeeded: count).littleEndian) { bytes.append(contentsOf: $0) }
        }
        func add(_ text: String?, isAttribute: Bool = false) {
            var text = text ?? ""
            text.withUTF8 { characters in
                add(characters.count)
                let start = bytes.count
                bytes.append(contentsOf: characters)
                // In XML, a line break in an attribute is the same as a space
                if isAttribute { for index in start..<bytes.count where bytes[index] < 0x20 { bytes[index] = 0x20 } }
            }
        }
        func add(_ node: XMLNode) {
            bytes.append(UInt8(truncatingIfNeeded: node.kind.rawValue))
            if let element = node as? XMLElement {
                add(element.name)
                for list in [element.namespaces ?? [], element.attributes ?? []] {
                    bytes.append(UInt8(truncatingIfNeeded: list.count))
                    for item in list {
                        add(item.name)
                        add(item.stringValue, isAttribute: true)
                    }
                }
                let children = element.children ?? []
                add(children.count)
                children.forEach(add)
            } else {
                add(node.name)
                add(node.stringValue)
            }
            if bytes.count > 1 << 16 {
                hash.update(data: bytes)
                bytes.removeAll(keepingCapacity: true)
            }
        }
        children?.forEach(add)
        hash.update(data: bytes)
        return Data(hash.finalize())
    }
}
