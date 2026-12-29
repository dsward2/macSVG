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

    /// For Undo: the edit only counts if nobody else has changed the same thing before it. Older versions of macSVG
    /// do not know this, so it is not there in other edits.
    private var mustFit: Bool?

    /// Made without a connection. Others can have worked on the same thing for hours since, and did not see this edit.
    /// So their changes stay, and this only changes what is still as it was. Each command needs `isOffline` too.
    private var wasOffline: Bool?
    var isOffline: Bool { wasOffline ?? false }

    init(_ commands: [PlacedCommand] = [], mustFit: Bool = false, isOffline: Bool = false) {
        self.commands = commands
        self.mustFit = mustFit ? true : nil
        wasOffline = isOffline ? true : nil
    }

    /// False if someone else has changed what this Undo takes back. Does not change the document.
    func fits(_ document: XMLDocument) -> Bool {
        guard mustFit ?? false else { return true }
        // One command can depend on the ones before it. Not if each one is for another attribute, the usual case.
        var attributes: Set<Attribute> = []
        let areSeparate = commands.allSatisfy { Attribute($0.command).map { attributes.insert($0).inserted } ?? false }
        guard let document = areSeparate ? document : document.copy() as? XMLDocument else { return true }
        let index = ElementIndex(document, for: commands.map(\.command))
        var changedTexts: Set<String?> = []
        do {
            for placed in commands {
                guard let command = try placed.command(for: document, index: index, rule: .undo, changedTexts: &changedTexts) else { continue }
                if !areSeparate { _ = try command.apply(to: document, index: index) }
            }
            return true
        } catch { return false }
    }

    struct Result {
        /// The commands that were applied
        var commands: [EditCommand] = []
        /// The commands that change the document back, in the order to apply them
        var inverse: [EditCommand] = []
        /// The same with what they find, if asked for
        var placedInverse: [PlacedCommand] = []
        /// What was left out, for a message
        var conflicts: [String] = []
    }

    /// Changes the document. Never fails: what someone else sent can be wrong.
    func apply(to document: XMLDocument, placingInverse: Bool = false) -> Result {
        let index = ElementIndex(document, for: commands.map(\.command))
        var result = Result()
        var changedTexts: Set<String?> = [], deleted: Set<String> = []
        let rule = isOffline ? PlacedCommand.Rule.offline : .share

        for placed in commands {
            do {
                if case let .insert(node, _) = placed.command, let id = node.identifier, deleted.contains(id) { throw EditConflict.deleted }
                guard let command = try placed.command(for: document, index: index, rule: rule, changedTexts: &changedTexts) else {
                    if case let .remove(.element(id)) = placed.command { deleted.insert(id) }
                    continue
                }
                let inverse = try command.apply(to: document, index: index)
                result.inverse.append(inverse)
                if placingInverse { result.placedInverse.append(PlacedCommand(inverse, in: document, index: index)) }
                result.commands.append(command)
            } catch {
                let text = (error as? EditConflict ?? .notPossible).text
                if !result.conflicts.contains(text) { result.conflicts.append(text) }
                // It stays, so the edit must not add it again
                if case let .remove(.element(id)) = placed.command { deleted.insert(id) }
                // The edit can have removed the element that this puts back changed, so without this the element is lost
                if case .insert = placed.command {
                    for inverse in result.inverse.reversed() { _ = try? inverse.apply(to: document) }
                    return Result(conflicts: result.conflicts)
                }
            }
        }
        result.inverse.reverse()
        result.placedInverse.reverse()
        return result
    }

    /// The texts that the edit writes, not those in new elements
    var texts: [String] {
        commands.compactMap {
            switch $0.command {
            case let .setText(_, text): text
            case let .insert(node, _): node.text
            default: nil
            }
        }
    }

    // MARK: - drags

    var changesOnlyAttributes: Bool {
        commands.allSatisfy { if case .setAttribute = $0.command { true } else { false } }
    }

    /// Adds a later edit. During a drag, values that nobody needs anymore are replaced. `inverse` has the commands that
    /// take back this edit, and then takes back both. Returns false if the edits must stay apart.
    mutating func merge(_ other: SharedEdit, inverse: inout [EditCommand], otherInverse: [EditCommand]) -> Bool {
        // Other edits expect the document as it is between them
        guard changesOnlyAttributes, other.changesOnlyAttributes, mustFit == nil, other.mustFit == nil,
              isOffline == other.isOffline else { return false }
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
                commands[index].addChangedParts(of: placed)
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

// MARK: - Undo of a shared edit

/// What a command that changes something back restores. Not for texts, which have no name.
enum EditTarget: Hashable {
    case attribute(element: String, name: String)
    case name(String)
    case place(String)
    /// An element that was removed, with everything in it
    case removed(String)

    init?(_ inverse: EditCommand) {
        switch inverse {
        case let .setAttribute(element, name, _, _): self = .attribute(element: element, name: name)
        case let .setName(element, _): self = .name(element)
        case let .move(.element(id), _): self = .place(id)
        case let .insert(node, _):
            guard let id = node.identifier else { return nil }
            self = .removed(id)
        default: return nil
        }
    }
}

/// An edit that someone made in the document of someone else.
///
/// Undo goes back to what was there right before the edit. While the edit is on its way to the owner, an edit of
/// another person can come before it. Then that is not what it was when the edit was made.
final class SharedEditOrigin {
    private var targets: Set<EditTarget> = []
    /// What changes the edit back, since it was applied again after an edit of someone else
    private var inverses: [EditTarget: PlacedCommand]?

    /// Adds a change to the edit. Returns what the edit did not change before.
    func add(_ inverse: [EditCommand]) -> Set<EditTarget> {
        let new = Set(inverse.compactMap(EditTarget.init)).subtracting(targets)
        targets.formUnion(new)
        return new
    }

    func didApplyAgain(inverse: [PlacedCommand]) {
        // The last change is first, so the first change of the same thing stays
        inverses = inverse.reduce(into: [:]) { result, command in
            if let target = EditTarget(command.command) { result[target] = command }
        }
    }

    /// The change to make for Undo. Nil if someone else had deleted the element before the edit did.
    func present(_ change: PlacedCommand, _ target: EditTarget) -> PlacedCommand? {
        guard let inverses else { return change }
        guard let inverse = inverses[target] else {
            if case .removed = target { return nil }
            return change
        }
        switch target {
        // The step can have changed the value again since
        case .attribute, .name: return inverse.restoringOnly(change)
        case .place, .removed: return inverse
        }
    }
}
