//
//  EditCommandList.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// Edit commands that belong together, for Objective-C. To change an open document, use
/// `-[MacSVGDocument changeWithEditCommands:actionName:gesture:error:]`, which also updates the window.
@objc(MacSVGEditCommandList)
final class EditCommandList: NSObject {
    let commands: [EditCommand]

    /// For a list that changes something back: the commands with what they find. Otherwise empty.
    let inverses: [PlacedCommand]

    /// For a list that changes back an edit of a document that someone else shares
    var origin: Origin?

    /// The edit, and what this list was the first to change in it
    typealias Origin = (edit: SharedEditOrigin, targets: Set<EditTarget>)

    init(_ commands: [EditCommand]) {
        self.commands = commands
        inverses = []
    }

    init(inverses: [PlacedCommand]) {
        commands = inverses.map(\.command)
        self.inverses = inverses
    }

    /// Reads commands from the JSON that `message()` makes.
    @objc init(message: Data) throws {
        commands = try JSONDecoder().decode([EditCommand].self, from: message)
        inverses = []
    }

    /// Sets an attribute of an element, or removes it if `value` is nil.
    @objc(initWithElement:attribute:value:)
    convenience init(element: XMLElement, attribute name: String, value: String?) {
        self.init([.setAttribute(element: element.commandID, name: name, value: value)])
    }

    /// Gives an attribute another name. It keeps its value and its place.
    @objc(initWithElement:renameAttribute:to:)
    convenience init(element: XMLElement, renameAttribute oldName: String, to newName: String) {
        let position = element.attributes?.firstIndex { $0.name == oldName }
        self.init([
            .setAttribute(element: element.commandID, name: oldName, value: nil),
            .setAttribute(element: element.commandID, name: newName,
                          value: element.attribute(forName: oldName)?.stringValue ?? "", position: position)
        ])
    }

    /// Adds a copy of an element, with everything in it, to another element.
    @objc(initWithNewElement:parent:index:error:)
    convenience init(newElement: XMLElement, parent: XMLElement, index: Int) throws {
        self.init([.insert(try EditNode(newElement), at: EditPlace(parent: parent.commandID, index: index))])
    }

    /// Adds copies of elements, with everything in them, side by side.
    @objc(initWithNewElements:parent:index:error:)
    convenience init(newElements: [XMLElement], parent: XMLElement, index: Int) throws {
        self.init(try newElements.enumerated().map { offset, element in
            .insert(try EditNode(element), at: EditPlace(parent: parent.commandID, index: index + offset))
        })
    }

    /// Puts a copy of `newElement`, with everything in it, in the place of an element.
    @objc(initWithElement:replacedWith:error:)
    convenience init(element: XMLElement, replacedWith newElement: XMLElement) throws {
        var node = try EditNode(newElement)
        node.spaceBefore = element.hiddenSpaceBefore
        self.init([.remove(node: .element(element.commandID)), .insert(node, at: try element.place())])
    }

    /// Adds a copy of an element, and moves other elements into it, behind what is in it already.
    /// An element that is inside another one of them stays there.
    @objc(initWithNewElement:parent:index:enclosing:error:)
    convenience init(newElement: XMLElement, parent: XMLElement, index: Int, enclosing elements: [XMLElement]) throws {
        self.init([.insert(try EditNode(newElement), at: EditPlace(parent: parent.commandID, index: index))]
            + elements.outermost.enumerated().map { offset, element in
                .move(node: .element(element.commandID),
                      to: EditPlace(parent: newElement.commandID, index: newElement.childCount + offset))
            })
    }

    /// Moves elements side by side, in this order, before the first other child at or after `index`.
    /// `index` counts the present children. An element that is inside another one of them stays there.
    /// There are no commands if all elements are in their places already.
    @objc(initWithMovedElements:toParent:index:)
    convenience init(movedElements: [XMLElement], to parent: XMLElement, index: Int) {
        let moved = movedElements.outermost
        let next = (parent.children ?? []).dropFirst(index).first { child in !moved.contains { $0 === child } }
        var children = parent.children ?? []
        var commands: [EditCommand] = []
        // The last one first: then those that are side by side in the right order already do not move
        var following = next
        for element in moved.reversed() {
            let oldIndex = children.firstIndex { $0 === element }
            if let oldIndex { children.remove(at: oldIndex) }
            let newIndex = children.firstIndex { $0 === following } ?? children.count
            children.insert(element, at: newIndex)
            if newIndex != oldIndex {
                commands.append(.move(node: .element(element.commandID), to: EditPlace(parent: parent.commandID, index: newIndex)))
            }
            following = element
        }
        self.init(commands)
    }

    /// Removes nodes with everything in them. Texts that are side by side then become one, as they will
    /// when the file is read again.
    @objc(initWithRemovedNodes:error:)
    convenience init(removedNodes: [XMLNode]) throws {
        // From the end of the document, so that the places of the others stay right
        let removed = removedNodes.outermost.map { (node: $0, path: $0.path) }
            .sorted { $1.path.lexicographicallyPrecedes($0.path) }.map(\.node)
        var commands: [EditCommand] = try removed.map { node in
            if let element = node as? XMLElement { return .remove(node: .element(element.commandID)) }
            return .remove(node: .child(try node.place()))
        }

        let removedIDs = Set(removed.map(ObjectIdentifier.init))
        var parents: Set<ObjectIdentifier> = []
        for case let parent as XMLElement in removed.map(\.parent) where parents.insert(ObjectIdentifier(parent)).inserted {
            let texts = (parent.children ?? []).filter { !removedIDs.contains(ObjectIdentifier($0)) }.map(\.plainText)
            var end = texts.count
            while end > 0 {
                let start = texts[..<end].lastIndex(of: nil).map { $0 + 1 } ?? 0
                if end - start > 1 {
                    for index in (start + 1 ..< end).reversed() {
                        commands.append(.remove(node: .child(EditPlace(parent: parent.commandID, index: index))))
                    }
                    commands.append(.setText(node: .child(EditPlace(parent: parent.commandID, index: start)),
                                             text: texts[start..<end].compactMap { $0 }.joined()))
                }
                end = start - 1
            }
        }
        self.init(commands)
    }

    /// Makes an element the same as `newElement`, which has the same `macsvgid`. Only what is different changes.
    /// Hidden white space, see `EditNode`, stays: parsed text does not have it.
    ///
    /// `shownElement` is what someone saw and then changed to `newElement`: the same as `element`, but its texts can
    /// have other white space. Texts that are the same in both do not change.
    @objc(initWithElement:shownAs:changedTo:error:)
    convenience init(element: XMLElement, shownAs shownElement: XMLElement?, changedTo newElement: XMLElement) throws {
        guard let id = element.identifier else { throw EditCommandError.missingIdentifier }
        guard id == newElement.identifier else { throw EditCommandError.identifierCannotChange }
        let old = try EditNode(element)
        let shown = try shownElement.map(EditNode.init)
        self.init(EditCommand.changes(from: shown.flatMap { $0.hasSameNodes(as: old) ? $0 : nil } ?? old, to: try EditNode(newElement)))
    }

    /// All commands of the lists, in order.
    @objc(initWithLists:)
    convenience init(lists: [EditCommandList]) {
        self.init(lists.flatMap(\.commands))
    }

    @objc var isEmpty: Bool { commands.isEmpty }

    @objc func message() throws -> Data {
        try JSONEncoder().encode(commands)
    }

    /// Changes the XML only, completely or not at all. Returns the commands that change it back.
    @objc(applyToXMLDocument:error:)
    func apply(to document: XMLDocument) throws -> EditCommandList {
        EditCommandList(inverses: try EditCommand.apply(commands, to: document))
    }

    /// True if the document is the same as before. `inverse` is the result of applying these commands: a command
    /// that sets what was there already is its own inverse.
    @objc(changeNothingWithInverse:)
    func changeNothing(inverse: EditCommandList) -> Bool {
        commands == inverse.commands.reversed()
    }

    /// If the commands only set or remove attributes: the names of the attributes, by the `macsvgid` of
    /// their element. Otherwise nil. Then nodes were added, removed or moved, or text has changed.
    @objc var changedAttributes: [String: Set<String>]? { EditCommand.attributesChanged(by: commands) }

    /// If the commands only add elements: their `macsvgid`, in order. Otherwise nil.
    @objc var addedElements: [String]? {
        var result: [String] = []
        for command in commands {
            guard case let .insert(node, _) = command, let identifier = node.identifier else { return nil }
            result.append(identifier)
        }
        return result
    }

    /// What the commands change in the page on the canvas, by the `macsvgid` of the elements
    struct PageChanges: Equatable {
        /// Moved and renamed elements are in both sets: removed from the old place, and added at the new one.
        var removed: Set<String> = []
        var added: Set<String> = []
        /// The elements whose own texts can be different. They can also be new or removed ones.
        var texts: Set<String> = []
        /// The names of the attributes that can be different
        var attributes: [String: Set<String>] = [:]
    }

    /// Nil if the page has to be loaded again to show the changes.
    var pageChanges: PageChanges? {
        var changes = PageChanges()
        func replace(_ id: String) {
            // Not in the page yet if these commands have added it
            if changes.added.insert(id).inserted { changes.removed.insert(id) }
        }
        for command in commands {
            switch command {
            case let .setAttribute(id, name, _, _):
                changes.attributes[id, default: []].insert(name)
            case let .setName(id, _):
                replace(id)
            case let .insert(node, place):
                if let id = node.identifier {
                    changes.added.insert(id)
                } else if case .processingInstruction = node.content {
                    return nil      // can be a link to a style sheet
                } else if let parent = place.parent {
                    changes.texts.insert(parent)
                }
            case let .remove(node: .element(id)):
                if changes.added.remove(id) == nil { changes.removed.insert(id) }
            case let .move(node: .element(id), _):
                replace(id)
            case let .setText(node: .child(place), _), let .remove(node: .child(place)):
                // Outside the root element, it can be a link to a style sheet
                guard let parent = place.parent else { return nil }
                changes.texts.insert(parent)
            case let .move(node: .child(place), to: newPlace):
                guard let parent = place.parent, let newParent = newPlace.parent else { return nil }
                changes.texts.formUnion([parent, newParent])
            case .setText(node: .element, _):
                return nil
            }
        }
        return changes
    }

    /// The names of the attributes that the commands set or remove, by the `macsvgid` of their elements, also if the
    /// commands change other things too.
    @objc var attributesInPage: [String: Set<String>] { pageChanges?.attributes ?? [:] }

    /// The elements in `changedAttributes`, by their `macsvgid`.
    @objc(changedElementsInXMLDocument:)
    func changedElements(in document: XMLDocument) -> [String: XMLElement] {
        document.elements(withIDs: Set((changedAttributes ?? [:]).keys))
    }
}

private extension XMLElement {
    /// Commands for an element without a `macsvgid` fail with `noSuchNode`.
    var commandID: String { identifier ?? "" }
}

private extension XMLNode {
    /// The place in the document: the index of each ancestor, and of this node.
    var path: [Int] { sequence(first: self, next: \.parent).map(\.index).reversed() }

    /// Nil for CDATA and for all other nodes.
    var plainText: String? {
        kind == .text && !xmlString(options: .nodePreserveCDATA).hasPrefix("<") ? stringValue ?? "" : nil
    }
}

private extension Array where Element: XMLNode {
    /// Without the nodes that are inside another node of the array, and without repeats.
    var outermost: [Element] {
        let all = Set(map(ObjectIdentifier.init))
        var used: Set<ObjectIdentifier> = []
        return filter { node in
            !sequence(first: node as XMLNode, next: \.parent).dropFirst().contains { all.contains(ObjectIdentifier($0)) }
                && used.insert(ObjectIdentifier(node)).inserted
        }
    }
}

// MARK: - Differences

private extension EditCommand {
    /// The commands that make an element the same as another one with the same `macsvgid`.
    static func changes(from old: EditNode, to new: EditNode) -> [EditCommand] {
        var removals: [EditCommand] = []
        var others: [EditCommand] = []
        addChanges(from: old, to: new, removals: &removals, others: &others)
        // An element can have moved to another parent, so remove all old ones first
        return removals + others
    }

    static func addChanges(from old: EditNode, to new: EditNode, removals: inout [EditCommand], others: inout [EditCommand]) {
        guard let id = old.identifier,
              case let .element(oldName, oldNamespaces, oldAttributes, oldChildren, _) = old.content,
              case let .element(newName, newNamespaces, newAttributes, newChildren, _) = new.content else { return }

        if oldName != newName { others.append(.setName(element: id, name: newName)) }
        others += attributeChanges(of: id, from: oldAttributes, to: newAttributes)
        func declarations(_ namespaces: [EditAttribute]) -> [EditAttribute] {
            namespaces.map { EditAttribute(name: $0.name.isEmpty ? "xmlns" : "xmlns:" + $0.name, value: $0.value) }
        }
        others += attributeChanges(of: id, from: declarations(oldNamespaces), to: declarations(newNamespaces))

        // Elements with the same macsvgid stay, and so do other nodes that are the same
        var oldIndexes = Array(oldChildren.indices), newIndexes = Array(newChildren.indices)
        for change in newChildren.map(\.matchKey).difference(from: oldChildren.map(\.matchKey)) {
            switch change {
            case let .remove(index, _, _):
                let child = oldChildren[index].identifier.map(EditNodeReference.element) ?? .child(EditPlace(parent: id, index: index))
                removals.append(.remove(node: child))
                oldIndexes[index] = -1
            case let .insert(index, _, _):
                others.append(.insert(newChildren[index], at: EditPlace(parent: id, index: index)))
                newIndexes[index] = -1
            }
        }
        for (oldIndex, newIndex) in zip(oldIndexes.filter { $0 >= 0 }, newIndexes.filter { $0 >= 0 })
        where !oldChildren[oldIndex].isSame(as: newChildren[newIndex]) {
            addChanges(from: oldChildren[oldIndex], to: newChildren[newIndex], removals: &removals, others: &others)
        }
    }

    static func attributeChanges(of id: String, from old: [EditAttribute], to new: [EditAttribute]) -> [EditCommand] {
        guard old != new else { return [] }
        let newNames = new.map(\.name)
        let kept = old.filter { newNames.contains($0.name) }
        let isSameOrder = kept.map(\.name) == newNames.filter { name in old.contains { $0.name == name } }
        // The macsvgid cannot be removed, so the others are placed around it
        let staying = isSameOrder ? kept : old.filter { $0.name == EditNode.identifierName }

        var commands: [EditCommand] = old.filter { attribute in !staying.contains { $0.name == attribute.name } }
            .map { .setAttribute(element: id, name: $0.name, value: nil) }
        for (position, attribute) in new.enumerated() {
            guard let present = staying.first(where: { $0.name == attribute.name }) else {
                commands.append(.setAttribute(element: id, name: attribute.name, value: attribute.value, position: position))
                continue
            }
            if present.value != attribute.value {
                commands.append(.setAttribute(element: id, name: attribute.name, value: attribute.value))
            }
        }
        return commands
    }
}

/// What makes two nodes the same one, before and after a change.
private enum MatchKey: Equatable {
    case element(String)
    case other(EditNode.Content)
}

private extension EditNode {
    var matchKey: MatchKey { identifier.map(MatchKey.element) ?? .other(content) }

    /// True if the places and the `macsvgid` of all nodes are the same, so that commands for one can be used on the other.
    func hasSameNodes(as other: EditNode) -> Bool {
        switch (content, other.content) {
        case let (.element(_, _, _, children, _), .element(_, _, _, otherChildren, _)):
            return identifier == other.identifier && children.count == otherChildren.count
                && zip(children, otherChildren).allSatisfy { $0.hasSameNodes(as: $1) }
        case (.text, .text), (.cdata, .cdata), (.comment, .comment), (.processingInstruction, .processingInstruction): return true
        default: return false
        }
    }

    /// Compares without the hidden white space.
    func isSame(as other: EditNode) -> Bool {
        guard case let .element(name, namespaces, attributes, children, _) = content,
              case let .element(otherName, otherNamespaces, otherAttributes, otherChildren, _) = other.content else {
            return content == other.content
        }
        return name == otherName && namespaces == otherNamespaces && attributes == otherAttributes
            && children.count == otherChildren.count && zip(children, otherChildren).allSatisfy { $0.isSame(as: $1) }
    }
}
