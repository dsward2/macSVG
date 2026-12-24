//
//  EditUndo.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// What one Undo takes back. A drag or a slider adds all its changes to one step.
@objc(MacSVGEditUndoStep)
final class EditUndoStep: NSObject {
    /// The commands that take back all changes, the last change first.
    @objc var inverse: EditCommandList { EditCommandList(commands) }

    private var commands: [EditCommand] = []

    /// The attributes that the commands at the start of the list restore, before one that is not `setAttribute`.
    private var restored: Set<Attribute> = []

    /// Elements that this step added. Undo removes them, so it does not need their attributes.
    private var added: Set<String> = []

    private struct Attribute: Hashable {
        var element: String
        var name: String
    }

    @objc init(inverse: EditCommandList) {
        super.init()
        add(inverse)
    }

    /// Adds what takes back a later change. Values from the middle of a drag are left out.
    @objc(addInverse:)
    func add(_ inverse: EditCommandList) {
        var newCommands: [EditCommand] = []     // the last change last
        for command in inverse.commands.reversed() {
            guard case let .setAttribute(element, name, value, position) = command else {
                restored = []
                if case let .remove(node: .element(id)) = command { added.insert(id) }
                newCommands.append(command)
                continue
            }
            if added.contains(element) { continue }
            let isNew = restored.insert(Attribute(element: element, name: name)).inserted
            // A value without a position: the attribute was there before the change, and still is.
            // So an earlier command in the list is enough to restore it.
            if !isNew && value != nil && position == nil { continue }
            newCommands.append(command)
        }
        commands = newCommands.reversed() + commands
    }
}

/// The whole document, for the older Undo that does not use edit commands. Both kinds of Undo can be mixed,
/// because this restores the same nodes: edit commands name text and comments by their place.
@objc(MacSVGUndoSnapshot)
final class UndoSnapshot: NSObject {
    private enum Content {
        case text(String)
        case copy(XMLElement)
    }

    private let content: Content?

    /// Text needs much less memory than a copy if there are many elements.
    @objc init(document: XMLDocument) {
        guard let root = document.rootElement() else {
            content = nil
            return
        }
        if root.readsBackTheSame {
            content = .text(document.xmlString(options: .nodePreserveCDATA))
        } else {
            content = (root.copy() as? XMLElement).map(Content.copy)
        }
    }

    /// Replaces the root element. If that is not possible, the document stays as it was.
    @objc(restoreDocument:error:)
    func restore(_ document: XMLDocument) throws {
        let root: XMLElement?
        switch content {
        case let .text(text):
            // White space between <tspan> elements must survive
            root = try OutlineXMLDocument(xmlString: text, options: [.nodePreserveCDATA, .nodePreserveWhitespace]).rootElement()
        case let .copy(element):
            root = element.copy() as? XMLElement
        case nil:
            root = nil
        }
        guard let root, let old = document.rootElement() else { throw CocoaError(.coderInvalidValue) }
        root.detach()
        // setRootElement(_:) would move the comments that follow the root element
        document.replaceChild(at: old.index, with: root)
    }
}

private extension XMLElement {
    /// False if parsing the text of this element would give other nodes than there are now.
    /// Only a line break or tab in an attribute can still change: XML reads it as a space.
    var readsBackTheSame: Bool {
        enum TextKind { case plain, cdata }
        var previous: TextKind?
        for node in children ?? [] {
            if node.kind == .text {
                let text = node.stringValue ?? ""
                let isPlain = node.xmlString(options: .nodePreserveCDATA).utf8.first != UInt8(ascii: "<")
                let kind: TextKind = isPlain ? .plain : .cdata      // in plain text, "<" is escaped
                // Parsing joins two texts of the same kind
                guard kind != previous, !text.utf8.contains(UInt8(ascii: "\r")) else { return false }
                switch kind {
                case .cdata:
                    guard !text.isEmpty, !text.contains("]]>") else { return false }
                case .plain:
                    // Parsing hides white space that stands alone
                    guard text.utf8.contains(where: { !" \t\n".utf8.contains($0) }) else { return false }
                }
                previous = kind
                continue
            }
            // Parsing also joins a text and the hidden white space that follows
            if previous == .plain && node.hiddenSpaceBefore != nil { return false }
            if let element = node as? XMLElement, !element.readsBackTheSame { return false }
            previous = nil
        }
        // Hidden white space at the end would be between the last text and the end tag
        guard previous == .plain, let last = children?.last else { return true }
        return (xmlString as NSString).hasSuffix("\(last.xmlString)</\(name ?? "")>")
    }
}
